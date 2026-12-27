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
    public var lowPower: Bool       // modo de bajo consumo de macOS
    public var gpuLoad: Double      // 0...1
    public var onBattery: Bool
    public var batteryLevel: Double // 0...1
    public var pressure: ProcessInfo.ThermalState   // cuánto está frenando macOS por calor
    public var away: Bool           // pantalla bloqueada o apagada: nadie oye el ventilador de cerca
    public var ambient: Double      // temperatura alrededor del Mac, estimada
    public init(cpuLoad: Double = 0, inCall: Bool = false, isNight: Bool = false, isCharging: Bool = false,
                lowPower: Bool = false, pressure: ProcessInfo.ThermalState = .nominal,
                gpuLoad: Double = 0, onBattery: Bool = false, batteryLevel: Double = 1,
                away: Bool = false, ambient: Double = ThermalModel.ambient) {
        self.cpuLoad = cpuLoad; self.inCall = inCall; self.isNight = isNight; self.isCharging = isCharging
        self.lowPower = lowPower; self.pressure = pressure
        self.gpuLoad = gpuLoad; self.onBattery = onBattery; self.batteryLevel = batteryLevel
        self.away = away; self.ambient = ambient
    }
    /// Cuánto trabajo hay: manda lo que más apriete, procesador o gráfica.
    public var demand: Double { max(cpuLoad, gpuLoad) }
    public var saving: Saving { Saving(onBattery: onBattery, level: batteryLevel, lowPower: lowPower) }
}

public enum Reason: Sendable, Equatable {
    case systemMode, noData, emergency, anticipating, heavyLoad, call, night, hotBattery, comfortable, warm, learned,
         hotSpot, sustained, throttling, saving, performance, idle, away, easing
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
    static let fastSmoothing = 4.0     // suavizado del punto caliente y de la carga
    static let lowerDelay = 10.0       // la demanda debe seguir baja este tiempo antes de frenar
    static let heatGain = 0.0004       // aire extra por cada grado y segundo sobre el objetivo
    static let heatDecay = 0.002       // y lo que se retira por segundo cuando ya ha enfriado
    static let demandSmoothing = 30.0  // trabajo sostenido, no un momento
    static let powerSmoothing = 8.0    // los vatios avisan antes que los grados
    static let slopeDoubt = 1.5        // errores típicos que se restan a la pendiente: el ruido no es subida
    static let idleDelay = 60.0        // calma necesaria antes de dejar que el ventilador pare
    static let awayBoost = 4.0         // grados que se adelanta la curva cuando no hay nadie delante
    static let easingMargin = 500.0    // rpm por encima de lo calculado para decir que está bajando
    static let learnedRamp = 5.0       // grados en los que lo aprendido entra o se retira

    private var history: [(time: Double, temp: Double)] = []
    private var lastRPM: Double?
    private var smoothed: Double?
    private var lastTime: Double?
    private var smoothedHot: Double?
    private var smoothedLoad: Double?
    private var smoothedPower: Double?
    private var extra = 0.0            // aire añadido porque el calor no baja
    private var lowerSince: Double?
    private var quickUntil = 0.0       // tras cambiar de modo o curva, la respuesta es inmediata
    private var lastGoodTime: Double?
    private var lastSetup: (mode: Mode, curve: Curve)?
    private var sustainedDemand = 0.0
    private var calmSince: Double?
    private var resting = false
    private var emergency = Emergency()
    public var inEmergency: Bool { emergency.active }

    /// Curvas cambiadas por el usuario.
    public var curves: [Mode: Curve] = [:]
    /// Lo aprendido sobre este Mac; corrige la curva del modo Inteligente dentro de límites.
    public var model: ThermalModel?

    public init() {}

    public func curve(for mode: Mode) -> Curve? { curves[mode] ?? mode.defaultCurve }

    /// Olvida lo observado: tras un reposo o sin datos, lo anterior no vale.
    private mutating func forget() {
        history = []; lastRPM = nil; smoothed = nil; smoothedHot = nil; smoothedLoad = nil; smoothedPower = nil
        extra = 0; lowerSince = nil; sustainedDemand = 0; calmSince = nil; resting = false
    }

    public mutating func decide(_ snapshot: Snapshot?, context: Context, mode: Mode, at time: Double) -> Decision {
        // Sin datos fiables se suelta el control y se olvida el estado.
        guard let s = snapshot, let fan = s.fan, fan.maxRPM > fan.minRPM,
              s.cpuAverage.isFinite, s.cpuHottest.isFinite, s.cpuHottest > 0 else {
            forget(); lastTime = nil
            // Una lectura suelta perdida no borra la emergencia; un hueco de verdad, sí.
            if lastGoodTime.map({ time - $0 > Self.maxGap }) ?? true { emergency = Emergency() }
            return Decision(command: .release, reason: .noData, slope: 0)
        }

        if let last = lastGoodTime, time - last > Self.maxGap || time < last { emergency = Emergency() }
        lastGoodTime = time
        var dt = 1.0
        if let last = lastTime {
            if time - last > Self.maxGap || time < last { forget() }
            else { dt = time - last }
        }
        lastTime = time
        // La media salta varios grados de un segundo a otro; sin filtrar, el ventilador la persigue.
        let temp = smoothed.map { $0 + (s.chip - $0) * dt / (Self.smoothing + dt) } ?? s.chip
        smoothed = temp
        let k = dt / (Self.fastSmoothing + dt)
        let hot = smoothedHot.map { $0 + (s.hottest - $0) * k } ?? s.hottest
        smoothedHot = hot
        // Un pico de un segundo no es trabajo: la carga se mira suavizada.
        let load = smoothedLoad.map { $0 + (context.demand - $0) * k } ?? context.demand
        smoothedLoad = load
        sustainedDemand += (context.demand - sustainedDemand) * dt / (Self.demandSmoothing + dt)
        if let watts = s.power {
            smoothedPower = smoothedPower.map { $0 + (watts - $0) * dt / (Self.powerSmoothing + dt) } ?? watts
        }
        history.append((time, s.chip))
        history.removeAll { time - $0.time > Self.window }
        let slope = Self.slope(history)

        guard let curve = curve(for: mode) else {
            lastRPM = nil; extra = 0; lowerSince = nil; calmSince = nil; resting = false
            emergency = Emergency()
            return Decision(command: .release, reason: .systemMode, slope: slope)
        }

        // Emergencia con histéresis: sin suavizado y por encima de cualquier contexto.
        if emergency.update(s.hottest, at: time) {
            lastRPM = fan.maxRPM
            lowerSince = nil; calmSince = nil; resting = false
            return Decision(command: .target(rpm: fan.maxRPM), reason: .emergency, slope: slope)
        }

        // Al cambiar de modo o de curva se empieza de cero: la respuesta debe notarse ya.
        if let setup = lastSetup, setup != (mode, curve) {
            extra = 0; lowerSince = nil; calmSince = nil; resting = false
            quickUntil = time + Self.lowerDelay
        }
        lastSetup = (mode, curve)

        let smart = mode == .smart
        // El punto óptimo se mueve con la situación: con batería se tolera más calor para gastar
        // menos. Enfriar de más no da rendimiento: eso solo se hace cuando macOS avisa (más abajo).
        // Potencia no ahorra: es lo que se ha pedido.
        let saving = mode == .power ? Saving.none : context.saving
        let demanding = mode != .quiet && saving <= .light && sustainedDemand > 0.55
        let start = curve.start + saving.shift, full = min(Curve.maxFull, curve.full + saving.shift)
        let target = (start + full) / 2
        let hotBattery = smart && context.isCharging && (s.battery ?? 0) > 38

        // En calma, Brisa suelta: macOS puede parar el ventilador, que es lo que menos gasta y suena.
        if mode != .power {
            let busy = context.pressure != .nominal || hotBattery
            if busy || temp > start + 2 || hot > 80 || load > 0.5 {
                calmSince = nil; resting = false
            } else if temp < start - 3 && hot < 72 && load < 0.35 && sustainedDemand < 0.25 {
                let since = calmSince ?? time
                calmSince = since
                if time - since >= Self.idleDelay { resting = true }
            } else {
                calmSince = nil
            }
        }
        if resting {
            lastRPM = nil; extra = 0; lowerSince = nil
            return Decision(command: .release, reason: .idle, slope: slope)
        }

        var effective = temp
        var reason: Reason = temp < start + 8 ? .comfortable : .warm

        let rise = Self.certainRise(history) * Self.horizon
        effective += min(rise, 10)
        if rise > 2 { reason = .anticipating }
        if smart && load > 0.6 && saving < .medium {
            effective += (load - 0.6) * 12
            reason = .heavyLoad
        }

        // Sin nadie delante, de día y enchufado, el ruido importa menos que el calor.
        // De noche no: el Mac puede estar junto a alguien que duerme.
        let boost = smart && context.away && !context.isNight && saving == .none ? Self.awayBoost : 0
        if boost > 0 && temp > start - boost && (reason == .warm || reason == .comfortable) { reason = .away }
        var fraction = min(1, max(0, (effective - start + boost) / max(10, full - start)))

        // Aprendido: si este Mac necesita más o menos aire que la curva para no pasar de la
        // temperatura objetivo, se corrige. Acotado, y sin escalones: un salto al cruzar un umbral
        // hacía subir y bajar el ventilador sin parar.
        if smart, let watts = smoothedPower, let model,
           let needed = model.fanNeeded(toHold: target, power: watts, ambient: context.ambient) {
            // Entra poco a poco desde el arranque de la curva.
            let entry = min(1, max(0, (temp - start) / Self.learnedRamp))
            // Quitar aire solo lejos del objetivo; pedir más, siempre. No depende de si la temperatura
            // sube: la pendiente es ruidosa y encender y apagar la rebaja hacía oscilar el ventilador.
            let room = min(1, max(0, (target - temp) / Self.learnedRamp))
            var correction = min(0.25, max(-(saving > .none ? 0.25 : 0.15) * room, needed - fraction))
            // Si con la velocidad más baja conocida ya bastaba, no hay motivo para añadir aire.
            if model.minimumIsEnough(toHold: target, power: watts, ambient: context.ambient) {
                correction = min(0, correction)
            }
            correction *= entry
            fraction = min(1, max(0, fraction + correction))
            if abs(correction) > 0.05 && reason != .anticipating { reason = .learned }
        }

        // Calor que no se va: la curva sola se quedaría corta, así que se añade aire poco a poco.
        // Con margen: unos grados sobre el objetivo no merecen más ruido ni más gasto.
        if temp > target + 5 { extra += (temp - target - 5) * dt * Self.heatGain }
        else if temp < target + 2 { extra -= dt * Self.heatDecay }
        extra = min(mode == .quiet ? 0.1 : 0.2, max(0, extra))
        if extra > 0 {
            fraction = min(1, fraction + extra)
            if extra > 0.05 && reason != .anticipating { reason = .sustained }
        }

        if fraction > saving.cap {
            fraction = saving.cap
            reason = .saving
        } else if saving >= .medium && temp > curve.start {
            reason = .saving
        }

        // Contexto: en Inteligente y Silencio. Se desvanece entre 80° y 90° de punto caliente,
        // sin saltos que hagan subir y bajar el ventilador.
        if smart || mode == .quiet {
            let calm: (factor: Double, why: Reason)? =
                context.inCall ? (0.6, .call) : context.isNight ? (0.75, .night) : nil
            let weight = min(1, max(0, (90 - hot) / 10))
            if let calm, weight > 0 {
                fraction *= 1 - (1 - calm.factor) * weight
                if weight > 0.5 { reason = calm.why }
            }
        }
        if hotBattery && fraction < 0.35 {
            fraction = 0.35
            reason = .hotBattery
        }

        // Lo que sigue manda sobre el silencio: un punto muy caliente, o macOS ya frenando.
        let onset = mode == .power ? 82.0 : smart ? 86 : 89
        let spot = min(1, max(0, (hot - onset) / (Self.emergencyOn - onset))) * 0.8
        if spot > fraction { fraction = spot; reason = .hotSpot }
        // Hay trabajo de verdad y macOS avisa de que el calor empieza a pesar: enfriar ahora
        // evita que frene. Con poca batería se prefiere ahorrar.
        if demanding && context.pressure == .fair && fraction < 0.65 { fraction = 0.65; reason = .performance }
        let throttled = switch context.pressure {
        case .serious: 0.75
        case .critical: 1.0
        default: 0.0
        }
        if throttled > fraction { fraction = throttled; reason = .throttling }

        var rpm = fan.minRPM + fraction * (fan.maxRPM - fan.minRPM)
        let previous = lastRPM ?? fan.rpm
        if let held = lastRPM, abs(rpm - held) < Self.deadband, rpm > fan.minRPM, rpm < fan.maxRPM { rpm = held }
        // Antes de frenar espera a que la calma dure, para no subir y bajar con cada pausa.
        // En una llamada se baja ya.
        if rpm < previous - 1 {
            let since = lowerSince ?? time
            lowerSince = since
            if time - since < Self.lowerDelay && reason != .call && time >= quickUntil { rpm = previous }
        } else {
            lowerSince = nil
        }
        rpm = min(rpm, previous + Self.rpmUpPerSecond * dt)
        rpm = max(rpm, previous - (time < quickUntil ? Self.rpmUpPerSecond : Self.rpmDownPerSecond) * dt)
        rpm = min(fan.maxRPM, max(fan.minRPM, rpm))
        lastRPM = rpm
        // Si todavía va claramente más rápido de lo que ya toca, el texto no puede decir lo contrario.
        if rpm > fan.minRPM + fraction * (fan.maxRPM - fan.minRPM) + Self.easingMargin { reason = .easing }
        return Decision(command: .target(rpm: rpm), reason: reason, slope: slope)
    }

    /// Cuánto sube con seguridad (°C/s): la pendiente menos su margen de error.
    static func certainRise(_ points: [(time: Double, temp: Double)]) -> Double {
        let s = slope(points)
        guard s > 0 else { return 0 }
        let n = Double(points.count)
        let mx = points.reduce(0) { $0 + $1.time } / n
        let my = points.reduce(0) { $0 + $1.temp } / n
        let spread = points.reduce(0) { $0 + ($1.time - mx) * ($1.time - mx) }
        let residual = points.reduce(0) { sum, p in
            let e = p.temp - my - s * (p.time - mx)
            return sum + e * e
        }
        return max(0, s - slopeDoubt * (residual / (n - 2) / spread).squareRoot())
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
