import BrisaCore
import Foundation
import Observation

@MainActor @Observable
final class Monitor {
    private(set) var snapshot: Snapshot?
    private(set) var decision: Decision?
    private(set) var history: [Double] = []
    private(set) var processes: [ProcessUsage] = []
    private(set) var context = Context()
    var mode: Mode = Mode(rawValue: UserDefaults.standard.string(forKey: "mode") ?? "") ?? .smart {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: "mode")
            tick()
            control.send(decision)
        }
    }

    let control = FanControl()
    @ObservationIgnored var onSample: (() -> Void)?
    @ObservationIgnored private let reader = SensorReader()
    @ObservationIgnored private var controller = Controller()
    @ObservationIgnored private var load = LoadMeter()
    @ObservationIgnored private var lastSample = 0.0
    @ObservationIgnored private var ticks = 0
    @ObservationIgnored private var timer: Task<Void, Never>?

    init() {
        timer = Task { [weak self] in
            while !Task.isCancelled {
                self?.sample()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private func sample() {
        snapshot = reader?.read()
        context = Context(cpuLoad: load.read(), inCall: SystemState.microphoneInUse(),
                          isNight: SystemState.isNight(), isCharging: SystemState.isCharging())
        if let s = snapshot {
            // Tras un reposo, la gráfica empieza de cero.
            if now - lastSample > 5 { history = [] }
            history.append(s.cpuAverage)
            if history.count > 60 { history.removeFirst(history.count - 60) }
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

    private func tick() {
        decision = controller.decide(snapshot, context: context, mode: mode, at: now)
    }

    func setControl(_ on: Bool) {
        // Al tomar el mando, la rampa parte de la velocidad real, no de la propuesta.
        if on { controller = Controller() }
        control.set(on)
        tick()
        control.send(decision)
    }
}
