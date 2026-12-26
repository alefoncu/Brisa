import AppKit
import BrisaCore
import Observation
import ServiceManagement

/// Lado de la app: envía órdenes al componente con permisos. Nunca escribe en el SMC.
@MainActor @Observable
final class FanControl {

    private(set) var installed = false
    private(set) var enabled = false
    private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled

    /// Lo que el usuario eligió con el interruptor. Un fallo apaga el control, pero no borra la elección.
    @ObservationIgnored private var wanted = UserDefaults.standard.bool(forKey: "controlWanted")
    /// Al abrir, o si estorbaba Macs Fan Control, se activa en cuanto se pueda.
    @ObservationIgnored private var pending = UserDefaults.standard.bool(forKey: "controlWanted")
    private(set) var active = false    // el componente confirmó que manda Brisa
    private(set) var status = "Manda macOS."
    /// Por qué no manda Brisa aunque se le haya pedido. nil si todo va como se eligió.
    private(set) var problem: String?

    /// Resultado de la última instalación; aparte de `status`, que cambia cada segundo.
    private(set) var installResult = ""
    @ObservationIgnored var onUnexpectedStop: ((String) -> Void)?
    @ObservationIgnored private var connection: NSXPCConnection?
    @ObservationIgnored private var activity: NSObjectProtocol?

    private var otherAppRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.crystalidea.macsfancontrol").isEmpty
    }

    func set(_ on: Bool) {
        wanted = on
        pending = false
        problem = nil
        UserDefaults.standard.set(on, forKey: "controlWanted")
        on ? start() : stop("Manda macOS.")
    }

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            status = "No se pudo cambiar el arranque: \(error.localizedDescription)"
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func start() {
        if otherAppRunning {
            status = "Cierra Macs Fan Control primero."
            problem = "Macs Fan Control está abierto. Ciérralo y Brisa tomará el control."
            pending = wanted
            return
        }
        guard let requirement = peerRequirement(identifier: helperServiceName) else {
            status = "Esta copia de Brisa no está firmada."
            problem = status
            return
        }
        let new = NSXPCConnection(machServiceName: helperServiceName, options: .privileged)
        new.remoteObjectInterface = NSXPCInterface(with: BrisaHelperProtocol.self)
        new.setCodeSigningRequirement(requirement)
        new.resume()
        connection = new
        enabled = true
        problem = nil
        status = "Conectando…"
        // Sin esto, App Nap podría retrasar el latido y el componente soltaría el mando.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Control del ventilador")
    }

    /// Instala el componente desde la app. La contraseña la pide macOS en su propio diálogo.
    func install() {
        guard let script = Bundle.main.url(forResource: "instalar", withExtension: "sh") else { return }
        let path = script.path(percentEncoded: false).replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let source = "do shell script \"/bin/sh \" & quoted form of \"\(path)\" with administrator privileges"
        // Se suelta antes sin dar aviso de fallo, y se recupera al terminar.
        enabled = false
        stop("Instalando…")
        problem = nil
        defer { pending = wanted }
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            installResult = "No se instaló: \(error[NSAppleScript.errorMessage] as? String ?? "cancelado")"
        } else {
            installResult = "Componente instalado a las \(Date().formatted(date: .omitted, time: .shortened))."
        }
        if !wanted { status = "Manda macOS." }
        NSLog("Brisa instalar: %@", installResult)
    }

    private func stop(_ message: String) {
        if enabled && wanted { onUnexpectedStop?(message) }
        status = message
        problem = wanted ? message : nil
        enabled = false
        active = false
        // Al cerrar la conexión, el componente devuelve el mando (solo si era de Brisa).
        connection?.invalidate()
        connection = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    /// Se llama cada segundo: la orden es también el latido.
    func send(_ decision: Decision?) {
        let exists = FileManager.default.fileExists(atPath: "/Library/PrivilegedHelperTools/\(helperServiceName)")
        if installed != exists { installed = exists }
        if pending && installed && !otherAppRunning {
            pending = false
            start()
        }
        guard enabled, let connection else { return }
        if otherAppRunning {
            stop("Se abrió Macs Fan Control: Brisa suelta el mando.")
            pending = wanted
            return
        }

        let failure: @Sendable (any Error) -> Void = { [weak self] _ in
            Task { @MainActor in
                if self?.enabled == true { self?.stop("El componente no responde. Manda macOS.") }
            }
        }
        guard let proxy = connection.remoteObjectProxyWithErrorHandler(failure) as? BrisaHelperProtocol else { return }
        if case .target(let rpm) = decision?.command {
            proxy.setFan(rpm: rpm) { [weak self] code in
                Task { @MainActor in self?.handle(GuardStatus(rawValue: code), forcing: true) }
            }
        } else {
            proxy.releaseFan { [weak self] code in
                Task { @MainActor in self?.handle(GuardStatus(rawValue: code), forcing: false) }
            }
        }
    }

    private func handle(_ result: GuardStatus?, forcing: Bool) {
        guard enabled else { return }
        switch result {
        case .ok:
            active = forcing
            status = forcing ? "Brisa controla el ventilador." : "Ahora manda macOS."
        case .otherController: stop("Otro programa está controlando el ventilador.")
        case .noSensors: stop("El componente no puede leer los sensores. Manda macOS.")
        case .writeFailed: stop("El Mac rechazó la orden. Manda macOS.")
        case .invalid, nil: stop("Orden no válida. Manda macOS.")
        }
    }
}
