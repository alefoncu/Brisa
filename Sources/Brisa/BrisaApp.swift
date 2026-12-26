import SwiftUI

@main
struct BrisaApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Brisa", id: "main") {
            MainView().environment(delegate.monitor)
        }
        .defaultSize(width: 1040, height: 680)
    }
}

/// Icono de la barra de menús hecho con AppKit: `MenuBarExtra` se redibujaba en bucle (~5 % de CPU).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let monitor = Monitor()
    private var item: NSStatusItem?
    private let popover = NSPopover()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.font = .monospacedDigitSystemFont(ofSize: 0, weight: .medium)
        item.button?.image = NSImage(systemSymbolName: "wind", accessibilityDescription: "Brisa")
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
        let title = monitor.snapshot?.cpuAverage.degrees ?? "—"
        // Solo se toca si cambia, para no redibujar la barra cada segundo.
        if item?.button?.title != title { item?.button?.title = title }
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
            }).environment(monitor))
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
