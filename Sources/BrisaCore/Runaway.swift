/// Una app que lleva mucho rato trabajando sin parar: suele ser algo atascado (una pestaña, una
/// compilación colgada) que calienta el Mac sin que nadie lo haya pedido.
public struct Runaway: Sendable, Equatable {
    public var name: String
    public var minutes: Int
}

public struct RunawayDetector: Sendable {
    public static let threshold = 80.0   // % de un núcleo
    public static let duration = 900.0   // un cuarto de hora seguido
    public static let awayDuration = 600.0   // sin nadie delante es más raro: basta con diez minutos
    static let grace = 30.0              // una pausa corta no reinicia la cuenta
    static let maxGap = 60.0             // tras un reposo se empieza de cero
    /// Son del sistema: no hay nada que cerrar.
    static let ignored: Set<String> = ["kernel_task", "WindowServer"]

    private var seen: [String: (since: Double, last: Double)] = [:]
    private var lastTime: Double?
    public init() {}

    /// Todas las que pasan del límite, de la que más tiempo lleva a la que menos. Se devuelven
    /// todas para que una app legítima no tape a la que de verdad está atascada.
    public mutating func update(_ processes: [ProcessUsage], at time: Double,
                                duration: Double = duration) -> [Runaway] {
        if let last = lastTime, time - last > Self.maxGap || time < last { seen = [:] }
        lastTime = time
        for p in processes where p.cpu >= Self.threshold && !p.isSystem && !Self.ignored.contains(p.name) {
            seen[p.name] = (seen[p.name]?.since ?? time, time)
        }
        seen = seen.filter { time - $0.value.last <= Self.grace }
        return seen.filter { $0.value.last - $0.value.since >= duration }
            .sorted { $0.value.since < $1.value.since }
            .map { Runaway(name: $0.key, minutes: Int((time - $0.value.since) / 60)) }
    }
}
