import Foundation

public enum Mode: String, CaseIterable, Sendable, Identifiable {
    case smart, quiet, power, system
    public var id: String { rawValue }
    /// Curva de fábrica; el usuario puede cambiarla.
    public var defaultCurve: Curve? {
        switch self {
        case .smart: Curve(start: 55, full: 90)
        case .quiet: Curve(start: 65, full: 95)
        case .power: Curve(start: 42, full: 75)
        case .system: nil
        }
    }
}

/// Temperatura media en la que empieza a acelerar y en la que llega al máximo.
public struct Curve: Codable, Sendable, Equatable {
    public static let startRange = 35.0...80.0
    public static let maxFull = 100.0
    public var start: Double
    public var full: Double
    /// Siempre válida: arranque dentro de rango y al menos 10° de recorrido.
    public init(start: Double, full: Double) {
        self.start = min(Self.startRange.upperBound, max(Self.startRange.lowerBound, start))
        self.full = min(Self.maxFull, max(self.start + 10, full))
    }
}

public struct Context: Sendable, Equatable {
    public var cpuLoad: Double      // 0...1
    public var inCall: Bool         // micrófono en uso
    public var isNight: Bool
    public var isCharging: Bool
    public init(cpuLoad: Double = 0, inCall: Bool = false, isNight: Bool = false, isCharging: Bool = false) {
        self.cpuLoad = cpuLoad; self.inCall = inCall; self.isNight = isNight; self.isCharging = isCharging
    }
}

public enum Reason: Sendable, Equatable {
    case systemMode, noData, emergency, anticipating, heavyLoad, call, night, hotBattery, comfortable, warm, learned
}

public enum Command: Sendable, Equatable {
    /// Brisa no toca nada: manda macOS.
    case release
    case target(rpm: Double)
}

public struct Decision: Sendable, Equatable {
    public var command: Command
    public var reason: Reason
    public var slope: Double   // °C por segundo
}

/// Lógica pura: no lee ni escribe hardware, por eso se puede probar entera.
public struct Controller: Sendable {
    public static let emergencyOn = 95.0
    public static let emergencyOff = 88.0
    static let rpmUpPerSecond = 600.0
    static let rpmDownPerSecond = 100.0
    static let smoothing = 8.0         // constante de tiempo (s) del suavizado de temperatura
    static let deadband = 250.0        // cambios menores no merecen mover el ventilador
    static let horizon = 12.0          // segundos que se anticipa
    static let window = 10.0           // ventana para la pendiente
    static let maxGap = 5.0            // un hueco mayor (reposo) descarta el historial

    private var history: [(time: Double, temp: Double)] = []
    private var lastRPM: Double?
    private var smoothed: Double?
    private var lastTime: Double?
    public private(set) var inEmergency = false

    /// Curvas cambiadas por el usuario.
    public var curves: [Mode: Curve] = [:]
    /// Lo aprendido sobre este Mac; corrige la curva del modo Inteligente dentro de límites.
    public var model: ThermalModel?

    public init() {}

    public func curve(for mode: Mode) -> Curve? { curves[mode] ?? mode.defaultCurve }

    public mutating func decide(_ snapshot: Snapshot?, context: Context, mode: Mode, at time: Double) -> Decision {
        // Sin datos fiables se suelta el control y se olvida el estado.
        guard let s = snapshot, let fan = s.fan, fan.maxRPM > fan.minRPM,
              s.cpuAverage.isFinite, s.cpuHottest.isFinite, s.cpuHottest > 0 else {
            history = []; lastRPM = nil; smoothed = nil; lastTime = nil; inEmergency = false
            return Decision(command: .release, reason: .noData, slope: 0)
        }

        var dt = 1.0
        if let last = lastTime {
            if time - last > Self.maxGap || time < last { history = []; lastRPM = nil; smoothed = nil }
            else { dt = time - last }
        }
        lastTime = time
        // La media salta varios grados de un segundo a otro; sin filtrar, el ventilador la persigue.
        let temp = smoothed.map { $0 + (s.cpuAverage - $0) * dt / (Self.smoothing + dt) } ?? s.cpuAverage
        smoothed = temp
        history.append((time, s.cpuAverage))
        history.removeAll { time - $0.time > Self.window }
        let slope = Self.slope(history)

        guard let curve = curve(for: mode) else {
            lastRPM = nil
            inEmergency = false
            return Decision(command: .release, reason: .systemMode, slope: slope)
        }

        // Emergencia con histéresis: sin suavizado y por encima de cualquier contexto.
        if s.cpuHottest >= Self.emergencyOn { inEmergency = true }
        else if s.cpuHottest < Self.emergencyOff { inEmergency = false }
        if inEmergency {
            lastRPM = fan.maxRPM
            return Decision(command: .target(rpm: fan.maxRPM), reason: .emergency, slope: slope)
        }

        let smart = mode == .smart
        var effective = temp
        var reason: Reason = temp < curve.start + 8 ? .comfortable : .warm

        let rise = max(0, slope) * Self.horizon
        effective += min(rise, 10)
        if rise > 2 { reason = .anticipating }
        if smart && context.cpuLoad > 0.6 {
            effective += (context.cpuLoad - 0.6) * 12
            reason = .heavyLoad
        }

        var fraction = min(1, max(0, (effective - curve.start) / (curve.full - curve.start)))

        // Aprendido: si este Mac necesita más o menos aire que la curva para no pasar de la
        // temperatura objetivo, se corrige. Acotado, para que un mal ajuste no haga daño.
        if smart, reason != .anticipating,
           let needed = model?.fanNeeded(toHold: (curve.start + curve.full) / 2, load: context.cpuLoad),
           temp > curve.start {
            // Por encima de la temperatura objetivo lo aprendido solo puede pedir más aire, nunca menos.
            let lowest = temp < (curve.start + curve.full) / 2 ? -0.15 : 0
            let correction = min(0.25, max(lowest, needed - fraction))
            if abs(correction) > 0.05 { fraction = min(1, max(0, fraction + correction)); reason = .learned }
        }

        // Contexto: en Inteligente y Silencio, y solo mientras no haga mucho calor.
        if (smart || mode == .quiet) && s.cpuHottest < 85 {
            if context.inCall { fraction *= 0.6; reason = .call }
            else if context.isNight { fraction *= 0.75; reason = .night }
        }
        if smart && context.isCharging && (s.battery ?? 0) > 38 && fraction < 0.35 {
            fraction = 0.35
            reason = .hotBattery
        }

        var rpm = fan.minRPM + fraction * (fan.maxRPM - fan.minRPM)
        let previous = lastRPM ?? fan.rpm
        if let held = lastRPM, abs(rpm - held) < Self.deadband, rpm > fan.minRPM, rpm < fan.maxRPM { rpm = held }
        rpm = min(rpm, previous + Self.rpmUpPerSecond * dt)
        rpm = max(rpm, previous - Self.rpmDownPerSecond * dt)
        rpm = min(fan.maxRPM, max(fan.minRPM, rpm))
        lastRPM = rpm
        return Decision(command: .target(rpm: rpm), reason: reason, slope: slope)
    }

    /// Pendiente por mínimos cuadrados; 0 si aún hay pocos datos.
    static func slope(_ points: [(time: Double, temp: Double)]) -> Double {
        guard points.count >= 4 else { return 0 }
        let n = Double(points.count)
        let mx = points.reduce(0) { $0 + $1.time } / n
        let my = points.reduce(0) { $0 + $1.temp } / n
        let num = points.reduce(0) { $0 + ($1.time - mx) * ($1.temp - my) }
        let den = points.reduce(0) { $0 + ($1.time - mx) * ($1.time - mx) }
        return den > 0 ? num / den : 0
    }
}
