/// Aprende cuánto enfría cada velocidad del ventilador en este Mac.
///
/// Con la temperatura estable, el calor que entra (vatios del sistema) es el que sale:
///   T = ambiente + vatios · R(ventilador)
/// Se guarda la resistencia térmica R por tramos de velocidad. Solo se aprende de momentos
/// estables, así da igual que quien mueve el ventilador sea la propia Brisa: a una velocidad
/// dada, R es una propiedad del Mac. Ocupa lo mismo tras una hora que tras un año.
public struct ThermalModel: Codable, Sendable, Equatable {
    public static let ambient = 25.0
    static let bins = 5
    static let binNeeded = 5.0      // momentos estables para fiarse de un tramo
    static let maxWeight = 240.0    // unas horas estables: una tarde rara no reescribe el tramo
    static let staleAfter = 1500    // momentos estables sin pisar un tramo antes de darlo por viejo
    static let minSpread = 0.25     // separación mínima entre la velocidad más baja y la más alta vistas
    static let minEffect = 0.05     // el aire tiene que bajar R al menos un 5 %

    struct Bin: Codable, Sendable, Equatable {
        var weight = 0.0, fan = 0.0, resistance = 0.0
        var seen: Int? = nil        // en qué muestra se actualizó por última vez
    }
    var table = [Bin](repeating: Bin(), count: bins)
    public private(set) var samples = 0

    public init() {}

    private enum CodingKeys: String, CodingKey { case table, samples }

    /// Un fichero de otro formato o estropeado se rechaza entero en vez de cerrar la app.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        table = try values.decode([Bin].self, forKey: .table)
        samples = try values.decode(Int.self, forKey: .samples)
        guard table.count == Self.bins,
              table.allSatisfy({ $0.weight >= 0 && $0.resistance.isFinite && $0.fan.isFinite }) else {
            throw DecodingError.dataCorruptedError(forKey: .table, in: values, debugDescription: "tramos no válidos")
        }
    }

    /// Los tramos que aún representan al Mac: uno que no se pisa desde hace mucho puede ser de
    /// antes de limpiarlo, de otro verano o de una mala postura.
    private var fresh: [Bin] { table.filter { samples - ($0.seen ?? samples) <= Self.staleAfter } }

    /// Un momento estable: temperatura, vatios, fracción 0…1 del recorrido del ventilador y el ambiente.
    public mutating func learn(temp: Double, power: Double, fan: Double, ambient: Double = ambient) {
        guard temp.isFinite, power.isFinite, fan.isFinite, ambient.isFinite, temp > ambient + 5, temp < 115,
              power >= 5, fan >= 0, fan <= 1 else { return }
        let i = min(Self.bins - 1, Int(fan * Double(Self.bins)))
        var bin = table[i]
        bin.weight = min(Self.maxWeight, bin.weight + 1)
        bin.fan += (fan - bin.fan) / bin.weight
        bin.resistance += ((temp - ambient) / power - bin.resistance) / bin.weight
        samples += 1
        // Un tramo abandonado empieza de nuevo en lugar de promediarse con el pasado.
        if let seen = bin.seen, samples - seen > Self.staleAfter {
            bin = Bin(weight: 1, fan: fan, resistance: (temp - ambient) / power)
        }
        bin.seen = samples
        table[i] = bin
    }

    /// Hacen falta dos velocidades distintas con datos de sobra.
    public var progress: Double {
        let best = fresh.map { min(1, $0.weight / Self.binNeeded) }.sorted(by: >)
        return (best[0] + best[1]) / 2
    }

    /// R según la velocidad, de menos a más aire. Más aire nunca puede enfriar menos: los tramos
    /// que por ruido digan lo contrario se promedian. nil si aún no hay con qué opinar.
    var curve: [(fan: Double, resistance: Double)]? {
        var points: [Bin] = []
        for bin in fresh where bin.weight >= Self.binNeeded {
            var next = bin
            while let last = points.last, last.resistance < next.resistance {
                let w = last.weight + next.weight
                next = Bin(weight: w, fan: (last.fan * last.weight + next.fan * next.weight) / w,
                           resistance: (last.resistance * last.weight + next.resistance * next.weight) / w)
                points.removeLast()
            }
            points.append(next)
        }
        guard let low = points.first, let high = points.last, high.fan - low.fan >= Self.minSpread,
              high.resistance < low.resistance * (1 - Self.minEffect) else { return nil }
        return points.map { ($0.fan, $0.resistance) }
    }

    public var isReady: Bool { curve != nil }

    /// ¿La velocidad más baja observada ya sobra para mantener `target`?
    public func minimumIsEnough(toHold target: Double, power: Double, ambient: Double = ambient) -> Bool {
        guard let curve, power >= 5, target > ambient + 10 else { return false }
        return curve[0].resistance <= (target - ambient) / power
    }

    /// Fracción de ventilador que mantendría `target` grados gastando `power` vatios.
    /// No se extrapola por debajo de la velocidad más baja observada.
    public func fanNeeded(toHold target: Double, power: Double, ambient: Double = ambient) -> Double? {
        guard let curve, power >= 5, target > ambient + 10 else { return nil }
        let needed = (target - ambient) / power
        if curve[0].resistance <= needed { return curve[0].fan }
        for (a, b) in zip(curve, curve.dropFirst()) where b.resistance <= needed {
            return a.fan + (b.fan - a.fan) * (a.resistance - needed) / (a.resistance - b.resistance)
        }
        return 1
    }
}

/// Espera dos minutos estables antes de aprender: mientras el Mac se está calentando o enfriando,
/// parte del calor se queda dentro y la cuenta no sale.
public struct LearningWindow: Sendable {
    static let span = 120.0
    private var points: [(time: Double, temp: Double, power: Double, fan: Double)] = []
    public init() {}

    public mutating func add(time: Double, temp: Double, power: Double, fan: Double,
                             ambient: Double = ThermalModel.ambient, into model: inout ThermalModel) {
        if let last = points.last, time - last.time > 3 || time <= last.time { points = [] }
        points.append((time, temp, power, fan))
        guard let first = points.first, time - first.time >= Self.span else { return }
        let half = points.count / 2
        let old = points.prefix(half), new = points.suffix(points.count - half)
        func mean(_ p: ArraySlice<(time: Double, temp: Double, power: Double, fan: Double)>,
                  _ value: ((time: Double, temp: Double, power: Double, fan: Double)) -> Double) -> Double {
            p.reduce(0) { $0 + value($1) } / Double(p.count)
        }
        let all = points[...]
        let watts = mean(all) { $0.power }
        let fans = points.map(\.fan)
        if abs(mean(new) { $0.temp } - mean(old) { $0.temp }) < 1.0,
           abs(mean(new) { $0.power } - mean(old) { $0.power }) < 0.15 * watts,
           fans.max()! - fans.min()! < 0.15 {
            model.learn(temp: mean(all) { $0.temp }, power: watts, fan: mean(all) { $0.fan }, ambient: ambient)
            points = []
        } else {
            points.removeAll { time - $0.time > Self.span - 10 }   // se desliza y vuelve a mirar
        }
    }
}
