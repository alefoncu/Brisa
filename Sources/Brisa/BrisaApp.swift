import SwiftUI

@main
struct BrisaApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Brisa", id: "main") {
            MainView().environment(delegate.monitor).environment(delegate.windowScreen)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Ajustes…") { delegate.showSettings() }.keyboardShortcut(",")
            }
        }
    }
}

/// Icono de la barra de menús hecho con AppKit: `MenuBarExtra` se redibujaba en bucle (~5 % de CPU).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
    let monitor = Monitor()
    let windowScreen = Screen()
    private let popoverScreen = Screen()
    private var touchBar: TouchBarController?
    private var item: NSStatusItem?
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?
    private var shown = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.imagePosition = .imageOnly
        self.item = item

        popover.behavior = .transient
        popover.delegate = self
        // Si la abre el inicio de sesión, se queda en la barra de menús sin mostrar la ventana.
        let event = NSAppleEventManager.shared().currentAppleEvent
        if event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            DispatchQueue.main.async { NSApp.windows.filter { $0.identifier?.rawValue.hasPrefix("main") == true }.forEach { $0.close() } }
        } else {
            NSApp.activate()   // sin icono en el Dock, la ventana podría quedar detrás
        }
        setUpTouchBar()
        monitor.onSample = { [weak self] in
            self?.updateTitle()
            // En segundo plano la Touch Bar no es de Brisa: no se toca.
            if NSApp.isActive { self?.touchBar?.refresh() }
        }
        updateTitle()
    }

    /// Vale para toda la app: ventana, popover y Ajustes.
    private func setUpTouchBar() {
        let controller = TouchBarController(monitor: monitor, screen: { [unowned self] in
            popover.isShown ? popoverScreen : windowScreen
        }, show: { [unowned self] detail in
            if popover.isShown {
                popoverScreen.detail = detail
            } else {
                windowScreen.detail = detail
                NSWorkspace.shared.open(Bundle.main.bundleURL)   // por si la ventana está cerrada
            }
        })
        windowScreen.onChange = { [weak controller] in controller?.refresh() }
        popoverScreen.onChange = { [weak controller] in controller?.refresh() }
        NSApp.touchBar = controller.bar
        touchBar = controller
    }

    func applicationDidBecomeActive(_ notification: Notification) { touchBar?.refresh() }

    private func updateTitle() {
        let temperature = monitor.snapshot?.cpuAverage.degrees ?? "—"
        let fan = monitor.snapshot?.fan
        let level = fan.map { MenuBarImage.level(rpm: $0.rpm, min: $0.minRPM, max: $0.maxRPM) } ?? 0
        let maxed = fan.map { MenuBarImage.isMaxed(rpm: $0.rpm, min: $0.minRPM, max: $0.maxRPM) } ?? false
        // Al máximo, con mucho calor o con el control perdido aparece el triángulo.
        let alert = monitor.heat == .veryHot || monitor.control.problem != nil

        // Las rpm exactas quedan al pasar el ratón por encima.
        var detail = "Procesador a \(temperature)"
        if let fan { detail += ", ventilador \(fan.word) (\(fan.rpm.rpmText) rpm)" }
        if item?.button?.toolTip != detail {
            item?.button?.toolTip = detail
            item?.button?.setAccessibilityLabel("Brisa. \(detail)")
        }
        // Solo se redibuja si cambia algo visible.
        let new = "\(temperature) \(level) \(maxed) \(alert)"
        if new != shown {
            shown = new
            item?.button?.image = MenuBarImage.make(temperature: temperature, level: level, maxed: maxed, alert: alert)
        }
    }

    @objc private func toggle() {
        guard let button = item?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            // El contenido se crea al abrir y se descarta al cerrar: oculto no consume nada.
            let content = NSHostingController(rootView: MenuView(open: { [weak self] in
                self?.popover.performClose(nil)
                NSApp.activate()
                NSWorkspace.shared.open(Bundle.main.bundleURL)   // reabre la ventana
            }, settings: { [weak self] in
                self?.popover.performClose(nil)
                self?.showSettings()
            }).environment(monitor).environment(popoverScreen))
            // El desglose es más alto que el resumen: el popover sigue al contenido.
            content.sizingOptions = .preferredContentSize
            popover.contentViewController = content
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            NSApp.activate()   // la Touch Bar es de la app que está en primer plano
            touchBar?.refresh()
        }
    }

    // Al cerrarse se suelta el contenido: oculto no sigue leyendo sensores ni procesos.
    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
        popoverScreen.detail = nil
        touchBar?.refresh()
    }

    /// Ventana propia: desde el popover de AppKit no se puede abrir una escena `Settings`.
    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView().environment(monitor)))
            window.title = "Ajustes de Brisa"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // Al cerrarla se descarta: oculta no consume nada.
    func windowWillClose(_ notification: Notification) { settingsWindow = nil }

    func applicationWillTerminate(_ notification: Notification) { monitor.saveMinute() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
