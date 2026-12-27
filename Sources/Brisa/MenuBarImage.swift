import AppKit

/// Lo que se ve en la barra de menús: la temperatura arriba y la fuerza del ventilador debajo,
/// con un triángulo a la izquierda cuando hay que mirar.
enum MenuBarImage {
    static let segments = 5

    /// Tramos encendidos: ninguno con el ventilador parado, al menos uno si gira.
    static func level(rpm: Double, min low: Double, max high: Double) -> Int {
        guard rpm >= 100, high > low else { return 0 }
        let fraction = Swift.min(1, Swift.max(0, (rpm - low) / (high - low)))
        return 1 + Int((fraction * Double(segments - 1)).rounded())
    }

    /// A partir del 95 % del recorrido el motor real ya está al máximo.
    static func isMaxed(rpm: Double, min low: Double, max high: Double) -> Bool {
        high > low && rpm >= low + 0.95 * (high - low)
    }

    /// Normalmente es una imagen plantilla (macOS la pinta en claro u oscuro). Con el ventilador
    /// al máximo lleva color, y el texto toma el de la barra.
    static func make(temperature: String, level: Int, maxed: Bool = false, alert: Bool = false) -> NSImage {
        let ink: NSColor = maxed ? .labelColor : .black
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: ink]
        let textSize = (temperature as NSString).size(withAttributes: attributes)
        let bar = 3.5, gap = 1.5
        let meter = Double(segments) * bar + Double(segments - 1) * gap
        let column = max(ceil(textSize.width), meter)
        let warning = maxed || alert
            ? NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold)
                    .applying(.init(paletteColors: maxed ? [.white, .systemRed] : [.white, .black])))
            : nil
        // La plantilla solo entiende de transparencia: el signo del triángulo se recorta.
        let mark = maxed ? warning : NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        let lead = warning == nil ? 0 : ceil(mark?.size.width ?? 0) + 3

        let image = NSImage(size: NSSize(width: lead + column, height: 20), flipped: false) { _ in
            if warning != nil, let mark {
                mark.draw(in: NSRect(x: 0, y: (20 - mark.size.height) / 2, width: mark.size.width, height: mark.size.height))
            }
            (temperature as NSString).draw(at: NSPoint(x: lead + (column - textSize.width) / 2, y: 5.5), withAttributes: attributes)
            for i in 0..<segments {
                let lit: NSColor = maxed ? .systemRed : ink
                (i < level ? lit : ink.withAlphaComponent(0.28)).setFill()
                let rect = NSRect(x: lead + (column - meter) / 2 + Double(i) * (bar + gap), y: 1.5, width: bar, height: 3.5)
                NSBezierPath(roundedRect: rect, xRadius: 1, yRadius: 1).fill()
            }
            return true
        }
        image.isTemplate = !maxed
        return image
    }
}
