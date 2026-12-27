import AppKit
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
    private(set) var model = Monitor.loadModel()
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
    @ObservationIgnored private var log = DecisionLog()
    // Lo estimado hace más de seis horas no sirve: la habitación ha podido cambiar.
    @ObservationIgnored private var ambient = AmbientMeter(
        last: Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: "ambientDate") < 21_600
            ? UserDefaults.standard.object(forKey: "ambient") as? Double : nil)
    @ObservationIgnored private var runawayWarnings: [String: Double] = [:]
    @ObservationIgnored private var bucket: [Snapshot] = []
    @ObservationIgnored private var bucketEnd = Date()
    @ObservationIgnored private var lastSample = 0.0
    @ObservationIgnored private var warnedHot = false
    @ObservationIgnored private var stall = StallDetector()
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

    private var now: Double { SystemState.monotonicNow() }

    func curve(for mode: Mode) -> Curve? { curves[mode] ?? mode.defaultCurve }

    func setCurve(_ curve: Curve?, for mode: Mode) {
        curves[mode] = curve
        let raw = Dictionary(uniqueKeysWithValues: curves.map { ($0.key.rawValue, $0.value) })
        UserDefaults.standard.set(try? JSONEncoder().encode(raw), forKey: "curves")
        apply()
    }

    /// Si el fichero no se entiende, se guarda aparte antes de empezar de cero.
    private static func loadModel() -> ThermalModel {
        if let model = Store.load(ThermalModel.self, "model.json") { return model }
        let file = Store.folder.appending(path: "model.json")
        let backup = Store.folder.appending(path: "model-anterior.json")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.moveItem(at: file, to: backup)
        return ThermalModel()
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
                          gpuLoad: SystemState.gpuLoad(), onBattery: battery.onBattery, batteryLevel: battery.level,
                          away: SystemState.isAway(),
                          ambient: ambient.read(snapshot?.skin, dt: now - lastSample, watts: snapshot?.power))
        if let s = snapshot {
            if now - lastSample > 5 { saveMinute() }   // lo anterior al reposo también cuenta
            let new = heatMeter.read(s, dt: now - lastSample)
            if heat != new { heat = new }
            learn(s)
            record(s)
            // Un aviso por episodio, y solo si dura: se rearma al volver a «Todo bien».
            if heat == .good { warnedHot = false }
            if !warnedHot, heatMeter.veryHotSeconds >= 60 {
                warnedHot = true
                let cause = processes.first { $0.cpu >= 100 && !$0.isSystem }.map { " Lo que más trabaja: \($0.name)." } ?? ""
                notify("Tu Mac está muy caliente", "Lleva un minuto con un punto a \(s.hottest.degrees).\(cause)")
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
        if let rpm = snapshot?.fan?.rpm {
            var asked: Double?
            if control.active, case .target(let target) = decision?.command { asked = target }
            if stall.update(asked: asked, actual: rpm, at: now) {
                notify("El ventilador no responde", "Brisa pide más aire del que da. Revisa que las rejillas estén libres.")
            }
        }
        if let s = snapshot, let d = decision {
            log.add(s, context: context, decision: d, mode: mode, active: control.active,
                    learned: usesLearning && model.isReady)
            if log.count >= 60 { saveLog() }
        }
        onSample?()
    }

    /// Avisa de una app que no para, solo si el Mac lo está pagando en calor o en ruido. Nunca de la
    /// que se está usando delante, ni durante una llamada: eso es trabajo, no un atasco.
    private func watch(_ top: [ProcessUsage]) {
        let away = context.away || (!context.inCall && SystemState.idleSeconds() > 300)
        let wait = away ? RunawayDetector.awayDuration : RunawayDetector.duration
        let found = runaway.update(top, at: now, duration: wait)
        guard notifies, !context.inCall, let s = snapshot else { return }
        let noisy = s.fan.map { $0.rpm > $0.minRPM + 300 } ?? false
        let front = away ? nil : NSWorkspace.shared.frontmostApplication?.bundleURL?.deletingPathExtension().lastPathComponent
        guard noisy || heat != .good,
              let app = found.first(where: { $0.name != front && now - (runawayWarnings[$0.name] ?? -.infinity) > 21_600 })
        else { return }
        runawayWarnings[app.name] = now
        notify("\(app.name) lleva \(app.minutes) min trabajando",
               "Está calentando el Mac. Si no lo esperabas, échale un vistazo.")
    }

    private func learn(_ s: Snapshot) {
        // Con el ventilador parado enfría otra física: no se mezcla.
        guard let fan = s.fan, fan.maxRPM > fan.minRPM, fan.rpm >= 100, let power = s.power,
              !context.isCharging, context.pressure == .nominal else { return }
        let fraction = min(1, max(0, (fan.rpm - fan.minRPM) / (fan.maxRPM - fan.minRPM)))
        let before = model.samples
        window.add(time: now, temp: s.chip, power: power, fan: fraction, ambient: context.ambient, into: &model)
        if model.samples != before { Store.save(model, "model.json") }
    }

    private func record(_ s: Snapshot) {
        bucket.append(s)
        bucketEnd = Date()
        if bucket.count >= 60 { saveMinute() }
    }

    /// Guarda lo acumulado aunque no llegue al minuto (reposo o cierre), para no dejar huecos.
    func saveMinute() {
        saveLog()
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

    /// Una línea por minuto en `registro.jsonl`, y de paso se recuerda el ambiente estimado.
    private func saveLog() {
        if let value = ambient.value {
            UserDefaults.standard.set(value, forKey: "ambient")
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "ambientDate")
        }
        if let entry = log.flush(at: Date()) {
            DecisionLog.append(entry, to: Store.folder.appending(path: "registro.jsonl"))
        }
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
