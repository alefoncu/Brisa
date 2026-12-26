/// Cuánto conviene ahorrar batería ahora mismo.
public enum Saving: Int, Sendable, Comparable {
    case none, light, medium, strong
    public static func < (a: Saving, b: Saving) -> Bool { a.rawValue < b.rawValue }

    public init(onBattery: Bool, level: Double, lowPower: Bool) {
        if lowPower { self = .strong }
        else if !onBattery { self = .none }
        else if level < 0.2 { self = .strong }
        else if level < 0.5 { self = .medium }
        else { self = .light }
    }
    /// Grados que se tolera de más antes de gastar energía en el ventilador.
    var shift: Double { [0, 2, 5, 8][rawValue] }
    /// Tope del ventilador mientras nada obligue a pasarlo (punto caliente, macOS frenando, emergencia).
    var cap: Double { [1, 0.85, 0.7, 0.55][rawValue] }
}

/// Máximo aire por calor extremo. Desde 100° es inmediato; entre 95° y 100° tiene que durar,
/// para que un pico de un segundo no dispare un minuto de ruido. Se sale al bajar de 88°.
public struct Emergency: Sendable {
    public static let instant = 100.0
    public static let confirmation = 3.0
    public private(set) var active = false
    private var since: Double?
    public init() {}

    @discardableResult
    public mutating func update(_ hot: Double, at time: Double) -> Bool {
        if hot >= Controller.emergencyOn {
            let start = since ?? time
            since = start
            if hot >= Self.instant || time - start >= Self.confirmation { active = true }
        } else {
            since = nil
            if hot < Controller.emergencyOff { active = false }
        }
        return active
    }
}
