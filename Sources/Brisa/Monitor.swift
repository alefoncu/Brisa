import BrisaCore
import Foundation
import Observation
import UserNotifications

/// Un minuto de historial.
struct Minute: Codable, Identifiable {
    var date: Date
    var temp: Double
    var hottest: Double
    var rpm: Double
    var id: Date { date }
}

enum BatteryRule: String, CaseIterable, Identifiable {
    case same, quiet, power
    var id: String { rawValue }
    var title: String {
        switch self {
        case .same: "Igual que enchufado"
        case .quiet: "Silencio"
        case .power: "Potencia"
        }
    }
}

/// Ficheros propios en Application Support; todo se queda en el Mac.
private enum Store {
    static let folder: URL = {
        let url = URL.applicationSupportDirectory.appending(path: "Brisa", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    static func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        (try? Data(contentsOf: folder.appending(path: name))).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
    static func save<T: Encodable>(_ value: T, _ name: String) {
        try? JSONEncoder().encode(value).write(to: folder.appending(path: name), options: .atomic)
    }
}

@MainActor @Observable
final class Monitor {
    private(set) var snapshot: Snapshot?
    private(set) var decision: Decision?
    private(set) var history: [Double] = []
    private(set) var minutes: [Minute] = Store.load([Minute].self, "history.json") ?? []
    private(set) var model = Store.load(ThermalModel.self, "model.json") ?? ThermalModel()
    private(set) var processes: [ProcessUsage] = []
    private(set) var context = Context()
    private(set) var onBattery = false

    var mode: Mode = Mode(rawValue: UserDefaults.standard.string(forKey: "mode") ?? "") ?? .smart {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "mode"); apply() }
    }
    var batteryRule = BatteryRule(rawValue: UserDefaults.standard.string(forKey: "batteryRule") ?? "") ?? .same {
        didSet { UserDefaults.standard.set(batteryRule.rawValue, forKey: "batteryRule"); apply() }
    }
    var usesLearning = UserDefaults.standard.object(forKey: "usesLearning") as? Bool ?? true {
        didSet { UserDefaults.standard.set(usesLearning, forKey: "usesLearning"); apply() }
    }
    var notifies = UserDefaults.standard.bool(forKey: "notifies") {
        didSet {
            UserDefaults.standard.set(notifies, forKey: "notifies")
            if notifies { askToNotify() }
        }
    }
    private(set) var notificationStatus = ""
    private(set) var curves: [Mode: Curve] = Monitor.loadCurves()

    let control = FanControl()
    @ObservationIgnored var onSample: (() -> Void)?
    @ObservationIgnored private let reader = SensorReader()
    @ObservationIgnored private var controller = Controller()
    @ObservationIgnored private var load = LoadMeter()
    @ObservationIgnored private var window = LearningWindow()
    @ObservationIgnored private var bucket: [Snapshot] = []
    @ObservationIgnored private var lastSample = 0.0
    @ObservationIgnored private var lastHotWarning = -1000.0
    @ObservationIgnored private var ticks = 0
    @ObservationIgnored private var timer: Task<Void, Never>?

    init() {
        UNUserNotificationCenter.current().delegate = NotificationBanner.shared
        control.onUnexpectedStop = { [weak self] message in self?.notify("Brisa ha soltado el ventilador", message) }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                self?.sample()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    /// El modo que de verdad se aplica: en batería, Inteligente puede cambiarse por otro.
    var effectiveMode: Mode {
        guard mode == .smart, onBattery else { return mode }
        return switch batteryRule {
        case .same: .smart
        case .quiet: .quiet
        case .power: .power
        }
    }

    func curve(for mode: Mode) -> Curve? { curves[mode] ?? mode.defaultCurve }

    func setCurve(_ curve: Curve?, for mode: Mode) {
        curves[mode] = curve
        let raw = Dictionary(uniqueKeysWithValues: curves.map { ($0.key.rawValue, $0.value) })
        UserDefaults.standard.set(try? JSONEncoder().encode(raw), forKey: "curves")
        apply()
    }

    private static func loadCurves() -> [Mode: Curve] {
        guard let data = UserDefaults.standard.data(forKey: "curves"),
              let raw = try? JSONDecoder().decode([String: Curve].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in
            Mode(rawValue: key).map { ($0, Curve(start: value.start, full: value.full)) }
        })
    }

    func forgetLearning() {
        model = ThermalModel()
        Store.save(model, "model.json")
        apply()
    }

    private func sample() {
        snapshot = reader?.read()
        context = Context(cpuLoad: load.read(), inCall: SystemState.microphoneInUse(),
                          isNight: SystemState.isNight(), isCharging: SystemState.isCharging())
        onBattery = SystemState.onBattery()
        if let s = snapshot {
            // Tras un reposo, la gráfica empieza de cero.
            if now - lastSample > 5 { history = []; bucket = [] }
            history.append(s.cpuAverage)
            if history.count > 60 { history.removeFirst(history.count - 60) }
            learn(s)
            record(s)
            if s.cpuHottest >= Controller.emergencyOn, now - lastHotWarning > 600 {
                lastHotWarning = now
                notify("Tu Mac está muy caliente", "Hay un punto a \(s.cpuHottest.degrees).")
            }
        }
        lastSample = now
        if ticks % 5 == 0 {
            Task { processes = await Task.detached { ProcessUsage.top() }.value }
        }
        ticks += 1
        tick()
        control.send(decision)
        onSample?()
    }

    private func learn(_ s: Snapshot) {
        guard let fan = s.fan, fan.maxRPM > fan.minRPM else { return }
        let fraction = fan.rpm < 100 ? 0 : min(1, max(0, (fan.rpm - fan.minRPM) / (fan.maxRPM - fan.minRPM)))
        let before = model.samples
        window.add(time: now, temp: s.cpuAverage, load: context.cpuLoad, fan: fraction, into: &model)
        if model.samples != before, model.samples % 6 == 0 { Store.save(model, "model.json") }
    }

    private func record(_ s: Snapshot) {
        bucket.append(s)
        guard bucket.count >= 60 else { return }
        let n = Double(bucket.count)
        minutes.append(Minute(date: Date(),
                              temp: bucket.reduce(0) { $0 + $1.cpuAverage } / n,
                              hottest: bucket.map(\.cpuHottest).max() ?? 0,
                              rpm: bucket.reduce(0) { $0 + ($1.fan?.rpm ?? 0) } / n))
        bucket = []
        minutes.removeAll { $0.date < Date().addingTimeInterval(-86_400) }
        Store.save(minutes, "history.json")
    }

    private func askToNotify() {
        Task {
            let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            notificationStatus = allowed ? "" : "macOS no deja avisar: actívalo en Ajustes del Sistema › Notificaciones › Brisa."
        }
    }

    func testNotification() {
        Task {
            let center = UNUserNotificationCenter.current()
            guard await center.notificationSettings().authorizationStatus == .authorized else { return askToNotify() }
            notify("Aviso de prueba", "Así te avisará Brisa.")
            try? await Task.sleep(for: .seconds(1))
            let delivered = await center.deliveredNotifications().contains { $0.request.identifier == "Aviso de prueba" }
            notificationStatus = delivered ? "Aviso enviado." : "macOS no ha mostrado el aviso."
        }
    }

    private func notify(_ title: String, _ body: String) {
        guard notifies else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: title, content: content, trigger: nil))
    }

    private func tick() {
        controller.curves = curves
        controller.model = usesLearning ? model : nil
        decision = controller.decide(snapshot, context: context, mode: effectiveMode, at: now)
    }

    private func apply() {
        tick()
        control.send(decision)
    }

    func setControl(_ on: Bool) {
        // Al tomar el mando, la rampa parte de la velocidad real, no de la propuesta.
        if on { controller = Controller() }
        control.set(on)
        apply()
    }
}
