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
    private(set) var heat = Heat.good
    private(set) var minutes: [Minute] = Store.load([Minute].self, "history.json") ?? []
    private(set) var model = Store.load(ThermalModel.self, "model.json") ?? ThermalModel()
    private(set) var processes: [ProcessUsage] = []
    private(set) var context = Context()

    var mode: Mode = Mode(rawValue: UserDefaults.standard.string(forKey: "mode") ?? "") ?? .smart {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "mode"); apply() }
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
    @ObservationIgnored private var heatMeter = HeatMeter()
    @ObservationIgnored private var load = LoadMeter()
    @ObservationIgnored private var window = LearningWindow()
    @ObservationIgnored private var runaway = RunawayDetector()
    @ObservationIgnored private var runawayWarnings: [String: Double] = [:]
    @ObservationIgnored private var bucket: [Snapshot] = []
    @ObservationIgnored private var bucketEnd = Date()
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

    func parts() -> [SensorGroup] { reader?.parts() ?? [] }

    private func sample() {
        snapshot = reader?.read()
        let battery = SystemState.battery()
        context = Context(cpuLoad: load.read(), inCall: SystemState.microphoneInUse(),
                          isNight: SystemState.isNight(), isCharging: SystemState.isCharging(),
                          lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
                          pressure: ProcessInfo.processInfo.thermalState,
                          gpuLoad: SystemState.gpuLoad(), onBattery: battery.onBattery, batteryLevel: battery.level)
        if let s = snapshot {
            if now - lastSample > 5 { saveMinute() }   // lo anterior al reposo también cuenta
            let new = heatMeter.read(s, dt: now - lastSample)
            if heat != new { heat = new }
            learn(s)
            record(s)
            if heat == .veryHot, now - lastHotWarning > 600 {
                lastHotWarning = now
                notify("Tu Mac está muy caliente", "Hay un punto a \(s.hottest.degrees).")
            }
        }
        lastSample = now
        if ticks % 5 == 0 {
            Task {
                let top = await Task.detached { ProcessUsage.top(8) }.value
                processes = Array(top.prefix(3))
                watch(top)
            }
        }
        ticks += 1
        tick()
        control.send(decision)
        onSample?()
    }

    /// Avisa de una app atascada, solo si el Mac lo está pagando en calor o en ruido.
    private func watch(_ top: [ProcessUsage]) {
        guard let found = runaway.update(top, at: now), let s = snapshot else { return }
        let noisy = s.fan.map { $0.rpm > $0.minRPM + 300 } ?? false
        guard noisy || heat != .good, now - (runawayWarnings[found.name] ?? -.infinity) > 21_600 else { return }
        runawayWarnings[found.name] = now
        notify("\(found.name) no para de trabajar",
               "Lleva \(found.minutes) min cargando el procesador y calienta el Mac. Si no lo esperabas, ciérralo.")
    }

    private func learn(_ s: Snapshot) {
        // Con el ventilador parado enfría otra física: no se mezcla.
        guard let fan = s.fan, fan.maxRPM > fan.minRPM, fan.rpm >= 100, let power = s.power else { return }
        let fraction = min(1, max(0, (fan.rpm - fan.minRPM) / (fan.maxRPM - fan.minRPM)))
        let before = model.samples
        window.add(time: now, temp: s.chip, power: power, fan: fraction, into: &model)
        if model.samples != before { Store.save(model, "model.json") }
    }

    private func record(_ s: Snapshot) {
        bucket.append(s)
        bucketEnd = Date()
        if bucket.count >= 60 { saveMinute() }
    }

    /// Guarda lo acumulado aunque no llegue al minuto (reposo o cierre), para no dejar huecos.
    func saveMinute() {
        if model.samples > 0 { Store.save(model, "model.json") }
        guard bucket.count >= 5 else { bucket = []; return }
        let n = Double(bucket.count)
        minutes.append(Minute(date: bucketEnd,
                              temp: bucket.reduce(0) { $0 + $1.cpuAverage } / n,
                              hottest: bucket.map(\.hottest).max() ?? 0,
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
        decision = controller.decide(snapshot, context: context, mode: mode, at: now)
    }

    private func apply() {
        tick()
        control.send(decision)
    }

    /// Lo que marca el selector: «macOS» es lo mismo que no controlar.
    var selected: Mode { control.enabled ? mode : .system }

    /// Máximo del punto caliente en la última hora.
    var lastHourPeak: Double? {
        let since = Date().addingTimeInterval(-3600)
        return minutes.filter { $0.date >= since }.map(\.hottest).max()
    }

    /// Elegir macOS suelta el ventilador; cualquier otro modo toma el mando.
    func select(_ new: Mode) {
        mode = new
        if new == .system {
            if control.enabled || control.problem != nil { setControl(false) }
        } else if control.installed && !control.enabled {
            setControl(true)
        }
    }

    func setControl(_ on: Bool) {
        // Al tomar el mando, la rampa parte de la velocidad real, no de la propuesta.
        if on { controller = Controller() }
        control.set(on)
        apply()
    }
}
