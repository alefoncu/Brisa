import Foundation

/// Aprende cómo se calienta y se enfría este Mac. Ajusta por mínimos cuadrados
///   dT/dt = k0 + k1·carga + k2·(T−30) + k3·ventilador·(T−30)
/// Solo guarda las sumas de la regresión: ocupa lo mismo tras una hora que tras un año.
public struct ThermalModel: Codable, Sendable, Equatable {
    public static let ambient = 30.0
    public static let samplesNeeded = 360      // una hora en ventanas de 10 s
    public static let heavyNeeded = 60         // y de ella, diez minutos de trabajo intenso
    public static let minimumFit = 0.3         // parte de los cambios de temperatura que debe explicar
    static let forgetting = 0.9995             // lo antiguo pesa cada vez menos (polvo, verano…)

    var xx = [[Double]](repeating: [0, 0, 0, 0], count: 4)
    var xy = [Double](repeating: 0, count: 4)
    var yy = 0.0
    public private(set) var heavy = 0
    public private(set) var samples = 0
    public private(set) var minFan = 1.0
    public private(set) var maxFan = 0.0

    public init() {}

    /// `fan` es la fracción 0…1 del recorrido del ventilador; 0 si está parado.
    public mutating func learn(temp: Double, slope: Double, load: Double, fan: Double) {
        guard [temp, slope, load, fan].allSatisfy(\.isFinite), temp > 15, temp < 115, abs(slope) < 3 else { return }
        let x = [1, load, (temp - Self.ambient) / 100, fan * (temp - Self.ambient) / 100]
        for i in 0..<4 {
            for j in 0..<4 { xx[i][j] = xx[i][j] * Self.forgetting + x[i] * x[j] }
            xy[i] = xy[i] * Self.forgetting + x[i] * slope
        }
        yy = yy * Self.forgetting + slope * slope
        samples += 1
        if load > 0.5 { heavy += 1 }
        minFan = min(minFan, fan)
        maxFan = max(maxFan, fan)
    }

    public var progress: Double {
        min(1, Double(samples) / Double(Self.samplesNeeded), Double(heavy) / Double(Self.heavyNeeded))
    }

    /// Coeficientes, solo si hay datos suficientes y dicen algo físicamente posible:
    /// más carga calienta y más ventilador enfría.
    public var coefficients: [Double]? {
        guard progress >= 1, maxFan - minFan >= 0.3 else { return nil }
        var a = xx, b = xy
        for i in 0..<4 { a[i][i] += 1e-6 }
        for col in 0..<4 {
            let pivot = (col..<4).max { abs(a[$0][col]) < abs(a[$1][col]) }!
            a.swapAt(col, pivot); b.swapAt(col, pivot)
            guard abs(a[col][col]) > 1e-9 else { return nil }
            for row in 0..<4 where row != col {
                let f = a[row][col] / a[col][col]
                for k in col..<4 { a[row][k] -= f * a[col][k] }
                b[row] -= f * b[col]
            }
        }
        let k = (0..<4).map { b[$0] / a[$0][$0] }
        guard k[1] > 0, k[3] < -0.05 else { return nil }
        // R²: si el ajuste apenas explica lo que pasó, no se usa.
        let residual = yy - (0..<4).reduce(0) { $0 + k[$1] * xy[$1] }
        let total = yy - xy[0] * xy[0] / xx[0][0]
        return total > 0 && 1 - residual / total >= Self.minimumFit ? k : nil
    }

    /// Fracción de ventilador que mantendría `target` grados con esta carga.
    public func fanNeeded(toHold target: Double, load: Double) -> Double? {
        guard let k = coefficients, target > Self.ambient + 10 else { return nil }
        let t = (target - Self.ambient) / 100
        return min(1, max(0, (k[0] + k[1] * load + k[2] * t) / (-k[3] * t)))
    }
}

/// Agrupa lecturas de un segundo en ventanas de 10 s para que el ruido no engañe al aprendizaje.
public struct LearningWindow: Sendable {
    private var points: [(time: Double, temp: Double, load: Double, fan: Double)] = []
    public init() {}

    public mutating func add(time: Double, temp: Double, load: Double, fan: Double, into model: inout ThermalModel) {
        if let last = points.last, time - last.time > 3 || time <= last.time { points = [] }
        points.append((time, temp, load, fan))
        guard let first = points.first, time - first.time >= 10 else { return }
        let n = Double(points.count)
        model.learn(temp: points.reduce(0) { $0 + $1.temp } / n,
                    slope: Controller.slope(points.map { ($0.time, $0.temp) }),
                    load: points.reduce(0) { $0 + $1.load } / n,
                    fan: points.reduce(0) { $0 + $1.fan } / n)
        points = []
    }
}
