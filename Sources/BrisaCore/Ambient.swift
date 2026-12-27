/// Estima la temperatura alrededor del Mac a partir de los sensores de la carcasa, que son los
/// más alejados del chip. No es un termómetro de la habitación: el uso templa la carcasa, así que
/// baja deprisa (eso solo puede ser el aire) y sube muy despacio.
public struct AmbientMeter: Sendable {
    public static let range = 15.0...35.0
    static let fall = 600.0    // constantes de tiempo, en segundos
    static let rise = 3600.0
    static let restingWatts = 12.0   // con más gasto, la carcasa se calienta por dentro
    public private(set) var value: Double?

    public init(last: Double? = nil) { value = last.map(Self.clamp) }

    private static func clamp(_ t: Double) -> Double { min(range.upperBound, max(range.lowerBound, t)) }

    /// Sin sensor se queda con lo último que supo, o con el valor supuesto de siempre.
    public mutating func read(_ skin: Double?, dt: Double, watts: Double? = nil) -> Double {
        if let skin, skin.isFinite, skin > 5 {
            let target = Self.clamp(skin)
            if let now = value {
                let step = min(60, max(0, dt))
                // Solo sube en reposo: trabajando, lo que se calienta es el Mac, no la habitación.
                if target < now || (watts ?? 0) < Self.restingWatts {
                    value = now + (target - now) * step / ((target < now ? Self.fall : Self.rise) + step)
                }
            } else {
                value = target
            }
        }
        return value ?? ThermalModel.ambient
    }
}
