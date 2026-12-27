/// El estado en palabras. No depende del modo: solo de lo caliente que está el Mac.
public enum Heat: Sendable, Equatable { case good, hot, veryHot }

/// Convierte lecturas en estado, con histéresis para que la palabra no parpadee.
public struct HeatMeter: Sendable {
    public private(set) var state = Heat.good
    private var smoothed: (average: Double, hottest: Double)?
    private var emergency = Emergency()
    private var clock = 0.0
    private var veryHotSince: Double?
    /// Cuánto lleva seguido «Muy caliente».
    public var veryHotSeconds: Double { veryHotSince.map { clock - $0 } ?? 0 }

    public init() {}

    public mutating func read(_ s: Snapshot, dt: Double = 1) -> Heat {
        // Tras un reposo, lo anterior ya no vale.
        if dt > Controller.maxGap { smoothed = nil; state = .good; emergency = Emergency(); veryHotSince = nil }
        clock += max(0, dt)
        let k = dt / (Controller.smoothing + dt)
        let average = smoothed.map { $0.average + (s.cpuAverage - $0.average) * k } ?? s.cpuAverage
        let hottest = smoothed.map { $0.hottest + (s.hottest - $0.hottest) * k } ?? s.hottest
        smoothed = (average, hottest)

        // Muy caliente sin suavizar y con la misma regla que la emergencia del ventilador:
        // desde 100° al instante, desde 95° si dura, y se sale al bajar de 88°.
        if emergency.update(s.hottest, at: clock) {
            state = .veryHot
        } else if average >= 75 || hottest >= 85 || (state != .good && (average >= 70 || hottest >= 80)) {
            state = .hot
        } else {
            state = .good
        }
        if state == .veryHot { veryHotSince = veryHotSince ?? clock } else { veryHotSince = nil }
        return state
    }
}
