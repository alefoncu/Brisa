import SwiftUI

@main
struct BrisaApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Brisa", id: "main") {
            MainView().environment(delegate.monitor)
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
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let monitor = Monitor()
    private var item: NSStatusItem?
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?
    private var symbol = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        item.button?.imagePosition = .imageLeading
        self.item = item

        popover.behavior = .transient
        // Si la abre el inicio de sesión, se queda en la barra de menús sin mostrar la ventana.
        let event = NSAppleEventManager.shared().currentAppleEvent
        if event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            DispatchQueue.main.async { NSApp.windows.filter { $0.identifier?.rawValue.hasPrefix("main") == true }.forEach { $0.close() } }
        }
        monitor.onSample = { [weak self] in self?.updateTitle() }
        updateTitle()
    }

    private func updateTitle() {
        var title = monitor.snapshot?.cpuAverage.degrees ?? "—"
        // Redondeadas a 50: el número no baila y la barra se redibuja menos.
        if let rpm = monitor.snapshot?.fan?.rpm { title += "  \(((rpm / 50).rounded() * 50).rpmText)" }
        // Solo se toca si cambia, para no redibujar la barra cada segundo.
        if item?.button?.title != title { item?.button?.title = title }
        // Sin icono, salvo que haya que mirar: mucho calor o control perdido.
        let new = monitor.heat == .veryHot || monitor.control.problem != nil ? "exclamationmark.triangle.fill" : ""
        if new != symbol {
            symbol = new
            item?.button?.image = new.isEmpty ? nil : NSImage(systemSymbolName: new, accessibilityDescription: "Brisa: atención")
        }
    }

    @objc private func toggle() {
        guard let button = item?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            // El contenido se crea al abrir y se descarta al cerrar: oculto no consume nada.
            popover.contentViewController = NSHostingController(rootView: MenuView(open: { [weak self] in
                self?.popover.performClose(nil)
                NSWorkspace.shared.open(Bundle.main.bundleURL)   // reabre la ventana
            }, settings: { [weak self] in
                self?.popover.performClose(nil)
                self?.showSettings()
            }).environment(monitor))
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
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
