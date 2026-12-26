/// El estado en palabras. No depende del modo: solo de lo caliente que está el Mac.
public enum Heat: Sendable, Equatable { case good, hot, veryHot }

/// Convierte lecturas en estado, con histéresis para que la palabra no parpadee.
public struct HeatMeter: Sendable {
    public private(set) var state = Heat.good
    private var smoothed: (average: Double, hottest: Double)?

    public init() {}

    public mutating func read(_ s: Snapshot, dt: Double = 1) -> Heat {
        // Tras un reposo, lo anterior ya no vale.
        if dt > Controller.maxGap { smoothed = nil; state = .good }
        let k = dt / (Controller.smoothing + dt)
        let average = smoothed.map { $0.average + (s.cpuAverage - $0.average) * k } ?? s.cpuAverage
        let hottest = smoothed.map { $0.hottest + (s.cpuHottest - $0.hottest) * k } ?? s.cpuHottest
        smoothed = (average, hottest)

        // Muy caliente sin suavizar: los mismos umbrales que la emergencia del ventilador.
        if s.cpuHottest >= Controller.emergencyOn || (state == .veryHot && s.cpuHottest >= Controller.emergencyOff) {
            state = .veryHot
        } else if average >= 75 || hottest >= 85 || (state != .good && (average >= 70 || hottest >= 80)) {
            state = .hot
        } else {
            state = .good
        }
        return state
    }
}
