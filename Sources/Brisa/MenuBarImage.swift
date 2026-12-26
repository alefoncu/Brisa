import AppKit

/// Lo que se ve en la barra de menús: la temperatura arriba y la fuerza del ventilador debajo.
/// Es una imagen plantilla: macOS la pinta en claro u oscuro según la barra.
enum MenuBarImage {
    static let segments = 5

    /// Tramos encendidos: ninguno con el ventilador parado, al menos uno si gira.
    static func level(rpm: Double, min low: Double, max high: Double) -> Int {
        guard rpm >= 100, high > low else { return 0 }
        let fraction = Swift.min(1, Swift.max(0, (rpm - low) / (high - low)))
        return 1 + Int((fraction * Double(segments - 1)).rounded())
    }

    static func make(temperature: String, level: Int, alert: Bool = false) -> NSImage {
        let text = NSAttributedString(string: temperature, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.black])
        let bar = 3.5, gap = 1.5
        let meter = Double(segments) * bar + Double(segments - 1) * gap
        let mark = alert ? NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil) : nil
        let width = max(ceil(text.size().width), meter)
        let image = NSImage(size: NSSize(width: width, height: 20), flipped: false) { _ in
            text.draw(at: NSPoint(x: (width - text.size().width) / 2, y: 5.5))
            if let mark {
                let h = 7.0, w = h * mark.size.width / mark.size.height
                mark.draw(in: NSRect(x: (width - w) / 2, y: 0, width: w, height: h))
                return true
            }
            for i in 0..<segments {
                NSColor.black.withAlphaComponent(i < level ? 1 : 0.28).setFill()
                let rect = NSRect(x: (width - meter) / 2 + Double(i) * (bar + gap), y: 1.5, width: bar, height: 3.5)
                NSBezierPath(roundedRect: rect, xRadius: 1, yRadius: 1).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
