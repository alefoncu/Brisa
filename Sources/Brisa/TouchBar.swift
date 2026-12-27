import AppKit
import BrisaCore
import Observation

/// Qué desglose está abierto en una superficie (ventana o popover): lo cambian la vista y la Touch Bar.
@MainActor @Observable
final class Screen {
    var detail: Detail? { didSet { onChange?() } }
    @ObservationIgnored var onChange: (() -> Void)?
}

/// La Touch Bar mientras Brisa está en primer plano. Con AppKit: solo se toca cuando cambia algo.
@MainActor
final class TouchBarController: NSObject, NSTouchBarDelegate {
    private let monitor: Monitor
    /// La superficie que se está usando: el popover si está abierto, si no la ventana.
    var screen: () -> Screen
    /// Abre un desglose, mostrando la ventana si no hay nada a la vista.
    var show: (Detail) -> Void
    let bar = NSTouchBar()

    private static let modes = Mode.allCases
    private let back = NSButton(title: "Atrás", image: symbol("chevron.left"), target: nil, action: nil)
    private let status = NSButton(title: "—", image: symbol("circle.fill"), target: nil, action: nil)
    private let picker = NSSegmentedControl(labels: TouchBarController.modes.map(\.title),
                                            trackingMode: .selectOne, target: nil, action: nil)
    private let fix = NSButton(title: "", target: nil, action: nil)
    private let fan = NSButton(title: "—", image: symbol("fan.fill"), target: nil, action: nil)
    private let cpu = NSButton(title: "—", image: symbol("cpu.fill"), target: nil, action: nil)

    private static func symbol(_ name: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
    }

    init(monitor: Monitor, screen: @escaping () -> Screen, show: @escaping (Detail) -> Void) {
        self.monitor = monitor
        self.screen = screen
        self.show = show
        super.init()
        for (button, action) in [(back, #selector(goBack)), (status, #selector(showTemperatures)), (fix, #selector(solve)),
                                 (fan, #selector(showScanner)), (cpu, #selector(showProcesses))] {
            button.target = self
            button.action = action
            button.imagePosition = .imageLeading
        }
        picker.target = self
        picker.action = #selector(pickMode)
        for i in Self.modes.indices { picker.setWidth(76, forSegment: i) }
        for button in [status, fan, cpu] { button.font = .monospacedDigitSystemFont(ofSize: 0, weight: .regular) }
        status.imageHugsTitle = true
        bar.delegate = self
        refresh()
    }

    private static func id(_ name: String) -> NSTouchBarItem.Identifier { .init("local.brisa.touchbar.\(name)") }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let views: [(String, NSView)] = [("back", back), ("status", status), ("modes", picker),
                                         ("fix", fix), ("fan", fan), ("cpu", cpu)]
        guard let view = views.first(where: { Self.id($0.0) == identifier })?.1 else { return nil }
        let item = NSCustomTouchBarItem(identifier: identifier)
        item.view = view
        return item
    }

    func refresh() {
        let snapshot = monitor.snapshot
        let control = monitor.control
        let detail = screen().detail

        status.title = snapshot.map { "\($0.cpuAverage.degrees) \(monitor.heat.title)" } ?? "Sin sensores"
        status.image = Self.symbol("circle.fill").withSymbolConfiguration(
            .init(paletteColors: [snapshot == nil ? .systemGray : NSColor(monitor.heat.color)]))
        status.setAccessibilityLabel("\(status.title). Ver temperaturas")
        fan.title = snapshot?.fan.map { "\($0.rpm.rpmText) rpm" } ?? "—"
        fan.setAccessibilityLabel("Ventilador a \(fan.title). Ver escáner térmico")
        cpu.title = "\(Int((monitor.context.cpuLoad * 100).rounded())) %"
        cpu.setAccessibilityLabel("Procesador al \(cpu.title). Ver procesos")
        picker.selectedSegment = Self.modes.firstIndex(of: monitor.selected) ?? -1

        let repair = !control.installed ? "Instalar control del ventilador…"
            : control.problem != nil ? "Reintentar"
            : control.outdated ? "Reinstalar componente…" : nil
        if let repair { fix.title = repair }

        var items: [String] = []
        if detail != nil { items.append("back") }
        items.append("status")
        if control.installed { items.append("modes") }
        if repair != nil { items.append("fix") }
        // Con «Atrás» o con un arreglo pendiente no caben los datos.
        if detail == nil && (repair == nil || !control.installed) { items += ["fan", "cpu"] }
        let identifiers = items.map(Self.id)
        if bar.defaultItemIdentifiers != identifiers { bar.defaultItemIdentifiers = identifiers }
    }

    @objc private func goBack() { screen().detail = nil }
    @objc private func showTemperatures() { show(.temperatures) }
    @objc private func showScanner() { show(.scanner) }
    @objc private func showProcesses() { show(.processes) }

    @objc private func pickMode() {
        monitor.select(Self.modes[picker.selectedSegment])
        refresh()
    }

    @objc private func solve() {
        if monitor.control.installed && monitor.control.problem != nil {
            monitor.select(monitor.mode)
        } else {
            monitor.control.install()
        }
        refresh()
    }
}
