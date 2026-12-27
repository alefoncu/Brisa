/// Un fallo de un instante (una lectura perdida, el componente reiniciándose) no debe dejar el
/// control apagado: se reintenta con esperas cada vez más largas y solo entonces se avisa.
public struct RetryPolicy: Sendable {
    static let delays = [2.0, 10, 60]
    static let healthy = 30.0          // tiempo seguido funcionando para volver a empezar la cuenta
    private var attempts = 0
    private var okSince: Double?
    public init() {}

    /// Cuándo volver a intentarlo; nil si ya no merece la pena.
    public mutating func failed(at time: Double) -> Double? {
        okSince = nil
        guard attempts < Self.delays.count else { return nil }
        defer { attempts += 1 }
        return time + Self.delays[attempts]
    }

    public mutating func succeeded(at time: Double) {
        let since = okSince ?? time
        okSince = since
        if time - since >= Self.healthy { attempts = 0 }
    }

    public mutating func reset() { attempts = 0; okSince = nil }
}

/// Se pide mucho aire y el ventilador no responde: algo le pasa al motor o a la rejilla.
public struct StallDetector: Sendable {
    static let shortfall = 1500.0
    static let patience = 20.0
    private var since: Double?
    private var reported = false
    public init() {}

    /// true una sola vez por episodio. `asked` es nil cuando Brisa no manda.
    public mutating func update(asked: Double?, actual: Double, at time: Double) -> Bool {
        guard let asked, asked - actual > Self.shortfall else { since = nil; reported = false; return false }
        let start = since ?? time
        since = start
        if reported || time - start < Self.patience { return false }
        reported = true
        return true
    }
}
