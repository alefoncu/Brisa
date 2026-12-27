/// Cuánto es mucho para cada pieza. Son límites orientativos de Brisa, no cifras oficiales de Apple.
public enum Level: Int, Comparable, Sendable {
    case normal, warm, hot
    public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
}

extension SensorGroup.Part {
    /// Desde qué temperatura está templada y desde cuál caliente.
    public var limits: (warm: Double, hot: Double) {
        switch self {
        case .cpu, .gpu: (75, 90)
        case .ssd, .wifi: (60, 70)
        case .charger: (60, 75)
        case .battery: (35, 40)
        }
    }

    /// Los extremos de la barra con la que se enseñan esos límites.
    public var range: ClosedRange<Double> { self == .battery ? 25...45 : 30...100 }

    /// Con la cifra redondeada, que es la que se enseña.
    public func level(_ temp: Double) -> Level {
        let t = temp.rounded()
        return t >= limits.hot ? .hot : t >= limits.warm ? .warm : .normal
    }
}
