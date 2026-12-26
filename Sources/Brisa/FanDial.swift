import SwiftUI

/// El ventilador girando dentro de su aro; lo importante (la temperatura) va encima, en el centro.
struct FanDial<Content: View>: View {
    var rpm: Double
    var fraction: Double
    var tint: Color
    var width: CGFloat
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.18), lineWidth: width)
            Circle().trim(from: 0, to: max(0.02, min(1, (fraction * 50).rounded() / 50)))
                .stroke(AngularGradient(colors: [tint.opacity(0.45), tint], center: .center,
                                        startAngle: .zero, endAngle: .degrees(360 * max(0.02, fraction))),
                        style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: tint.opacity(0.6), radius: width)
                .animation(.easeOut(duration: 0.3), value: (fraction * 50).rounded())
            Blades(rpm: reduceMotion ? 0 : rpm, color: NSColor(tint))
                .padding(width * 1.5)
                .accessibilityHidden(true)
            content
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// El giro lo hace Core Animation en el servidor de dibujo: la app no gasta CPU por fotograma.
private struct Blades: NSViewRepresentable {
    var rpm: Double
    var color: NSColor
    func makeNSView(context: NSViewRepresentableContext<Blades>) -> BladesView { BladesView() }
    func updateNSView(_ view: BladesView, context: NSViewRepresentableContext<Blades>) {
        view.color = color
        view.spin(rpm: rpm)
    }
}

private final class BladesView: NSView {
    private let rotor = CALayer()
    private let blades = CAShapeLayer()
    private var currentRPM = -1.0
    var color = NSColor.labelColor { didSet { if color != oldValue { needsDisplay = true } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        blades.path = turbinePath()
        blades.lineWidth = 0.4
        rotor.addSublayer(blades)
        layer?.addSublayer(rotor)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rotor.position = CGPoint(x: bounds.midX, y: bounds.midY)
        let scale = min(bounds.width, bounds.height) / 100
        blades.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        CATransaction.commit()
    }

    override func updateLayer() {
        // Tenues: la temperatura se lee encima.
        blades.fillColor = color.withAlphaComponent(0.17).cgColor
        blades.strokeColor = color.withAlphaComponent(0.4).cgColor
    }

    override var wantsUpdateLayer: Bool { true }

    func spin(rpm: Double) {
        // Solo se reajusta con cambios apreciables, partiendo del ángulo visible para no dar saltos.
        guard currentRPM < 0 || abs(rpm - currentRPM) > max(100, currentRPM * 0.05) || (rpm == 0) != (currentRPM == 0) else { return }
        currentRPM = rpm
        let angle = (rotor.presentation()?.value(forKeyPath: "transform.rotation.z") as? Double) ?? 0
        rotor.removeAnimation(forKey: "spin")
        rotor.setValue(angle, forKeyPath: "transform.rotation.z")
        guard rpm > 0 else { return }
        let animation = CABasicAnimation(keyPath: "transform.rotation.z")
        animation.fromValue = angle
        animation.toValue = angle + 2 * .pi
        animation.duration = 360 / (rpm / 4000 * 220)
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        rotor.add(animation, forKey: "spin")
    }
}

/// La misma aspa barrida que en el icono (Resources/icono.py), en un espacio de 100×100.
private func bladePath() -> CGPath {
    let scale = 46.0 / 304
    func point(_ radius: Double, _ degrees: Double) -> CGPoint {
        CGPoint(x: radius * scale * sin(degrees * .pi / 180), y: radius * scale * cos(degrees * .pi / 180))
    }
    let inner = 66.0, outer = 290.0, n = 40
    let back = (0...n).map { i -> (Double, Double) in
        let t = Double(i) / Double(n)
        return (inner + (outer - inner) * t, 56 * pow(t, 1.6))
    }
    let front = back.enumerated().map { i, p -> CGPoint in
        let t = Double(i) / Double(n)
        let width = 31 + 14 * sin(t * .pi / 2)
        return point(p.0, p.1 + width * (1 - max(0, t - 0.82) / 0.18 * 0.12))
    }
    let tip = (1..<12).map { i in
        point(outer + 14 * sin(.pi * Double(i) / 12), 56 + 45 * 0.88 * (1 - Double(i) / 12))
    }
    let path = CGMutablePath()
    path.addLines(between: front + tip + back.reversed().map { point($0.0, $0.1) })
    path.closeSubpath()
    return path
}

/// Las siete aspas, centradas en el origen.
private func turbinePath() -> CGPath {
    let blade = bladePath()
    let all = CGMutablePath()
    for i in 0..<7 { all.addPath(blade, transform: CGAffineTransform(rotationAngle: Double(i) * 2 * .pi / 7)) }
    return all
}
