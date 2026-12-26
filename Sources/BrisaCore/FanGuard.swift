import Foundation

/// Lo único que el guardián puede hacer con el Mac. En los tests es un Mac simulado.
public protocol FanHardware {
    func limits() -> (min: Double, max: Double)?
    func hottest() -> Double?
    func target() -> Double?
    func isForced() -> Bool?
    func force(rpm: Double) -> Bool
    func release() -> Bool
    /// Marca persistente de "lo forzó Brisa", para recuperar tras un cierre brusco.
    var forcedMarker: Bool { get nonmutating set }
}

public enum GuardStatus: Int, Sendable {
    case ok = 0
    case invalid          // petición sin sentido
    case noSensors        // no se puede leer: manda macOS
    case otherController  // otro programa está mandando en el ventilador
    case writeFailed      // el Mac rechazó la orden
}

/// Protecciones del lado con permisos: valen aunque la app falle, se cuelgue o pida una barbaridad.
public struct FanGuard<Hardware: FanHardware> {
    /// Sin órdenes durante este tiempo, el control vuelve a macOS.
    public static var timeout: Double { 5 }
    static var tolerance: Double { 50 }

    private struct Forced {
        var requested: Double
        var written: Double
        var heartbeat: Double
        var emergency: Bool
    }

    public let hardware: Hardware
    private var forced: Forced?
    public var isControlling: Bool { forced != nil }

    public init(hardware: Hardware) { self.hardware = hardware }

    /// Al arrancar: si una ejecución anterior murió con el ventilador forzado, se libera.
    public mutating func recover() {
        if hardware.forcedMarker { release() }
    }

    public mutating func request(rpm: Double, now: Double) -> GuardStatus {
        tick(now: now)
        guard rpm.isFinite, rpm >= 0 else { release(); return .invalid }
        guard let limits = hardware.limits(), limits.max > limits.min, let hot = hardware.hottest() else {
            release()
            return .noSensors
        }
        if forced == nil {
            // Si ya está en manual y no es cosa nuestra, no se toca.
            if !hardware.forcedMarker && hardware.isForced() != false { return .otherController }
        }

        let wanted = min(limits.max, max(limits.min, rpm))
        let emergency = isEmergency(hot, was: forced?.emergency ?? false)
        let value = emergency ? limits.max : wanted
        hardware.forcedMarker = true
        guard hardware.force(rpm: value) else { release(); return .writeFailed }
        forced = Forced(requested: wanted, written: value, heartbeat: now, emergency: emergency)
        return .ok
    }

    /// Se llama cada segundo, haya o no app al otro lado.
    public mutating func tick(now: Double) {
        guard var state = forced else {
            // Una liberación fallida se reintenta hasta que entre.
            if hardware.forcedMarker { release() }
            return
        }
        if now - state.heartbeat > Self.timeout || now < state.heartbeat { release(); return false }
        guard let limits = hardware.limits(), let hot = hardware.hottest() else { release(); return false }
        if !reassert(now: now) { return }

        // reassert puede haber reescrito la velocidad; el estado no cambia.
        state.emergency = isEmergency(hot, was: state.emergency)
        let value = state.emergency ? limits.max : state.requested
        if value != state.written {
            guard hardware.force(rpm: value) else { release(); return false }
            state.written = value
        }
        forced = state
    }

    /// macOS vuelve a automático cada pocos segundos y ordena parar el ventilador. Si no se
    /// corrige en milésimas, el motor se para y tarda segundos en volver. Barato: se llama 20 veces
    /// por segundo. Devuelve false si tuvo que soltar.
    @discardableResult
    public mutating func reassert(now: Double) -> Bool {
        guard let state = forced, now - state.heartbeat <= Self.timeout else { return true }
        // Una vez tomado el mando, cualquier cambio se corrige: macOS mueve la velocidad un instante
        // antes de volver a automático, y no hay forma fiable de distinguirlo de otro programa.
        let drifted = hardware.target().map { abs($0 - state.written) > Self.tolerance } ?? false
        if hardware.isForced() == false || drifted {
            guard hardware.force(rpm: state.written) else { release(); return false }
        }
        return true
    }

    public mutating func release() {
        forced = nil
        // La marca solo se borra si macOS recuperó de verdad el mando.
        if hardware.release() { hardware.forcedMarker = false }
    }

    private func isEmergency(_ hot: Double, was: Bool) -> Bool {
        hot >= Controller.emergencyOn || (was && hot >= Controller.emergencyOff)
    }
}
