import BrisaCore
import SwiftUI

extension Mode {
    var title: String {
        switch self {
        case .smart: "Inteligente"
        case .quiet: "Silencio"
        case .power: "Potencia"
        case .system: "macOS"
        }
    }
    var hint: String {
        switch self {
        case .smart: "Se adapta solo"
        case .quiet: "Menos ruido"
        case .power: "Máximo aire"
        case .system: "Sin intervenir"
        }
    }
    var tint: Color {
        switch self {
        case .smart: .cyan
        case .quiet: .indigo
        case .power: .orange
        case .system: .gray
        }
    }
}

extension Reason {
    var text: String {
        switch self {
        case .systemMode: "El ventilador lo controla macOS. Brisa solo observa."
        case .noData: "No puedo leer los sensores, así que no propondría nada: mandaría macOS."
        case .emergency: "Hay un punto a 95° o más. Máximo aire hasta bajar de 88°."
        case .anticipating: "La temperatura está subiendo. Me adelanto antes de que llegue el pico."
        case .heavyLoad: "El procesador está muy cargado. Subo un poco antes de que se note el calor."
        case .call: "El micrófono está en uso. Bajo el ruido mientras no haga mucho calor."
        case .night: "Es de noche. Priorizo el silencio mientras no haga mucho calor."
        case .hotBattery: "La batería está templada mientras carga. Añado algo de aire."
        case .comfortable: "Todo está fresco. No hace falta más ruido."
        case .warm: "Hace algo de calor. Ajusto el aire a la temperatura."
        case .learned: "Ajusto según lo que he aprendido de cómo se enfría tu Mac."
        }
    }
}

extension Double {
    var degrees: String { "\(Int(rounded()))°" }
    var rpmText: String { Int(rounded()).formatted(.number.grouping(.automatic).locale(Locale(identifier: "es_ES"))) }
}

extension View {
    func card(_ radius: CGFloat = 22) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: radius))
    }
}

/// Fondo de color que el cristal puede refractar. Solo se redibuja al cambiar de modo.
struct Backdrop: View {
    var tint: Color

    var body: some View {
        MeshGradient(width: 3, height: 3, points: [
            [0, 0], [0.5, 0], [1, 0],
            [0, 0.5], [0.6, 0.45], [1, 0.5],
            [0, 1], [0.5, 1], [1, 1],
        ], colors: [
            .blue.opacity(0.55), .blue.opacity(0.3), .black.opacity(0),
            .blue.opacity(0.25), tint.opacity(0.3), tint.opacity(0.15),
            .black.opacity(0), tint.opacity(0.2), tint.opacity(0.5),
        ])
        .background(.background)
        .animation(.easeInOut(duration: 0.8), value: tint)
        .ignoresSafeArea()
    }
}

/// Las aspas giran en proporción a las rpm reales (muy ralentizadas para que se vean).
struct FanView: View {
    var rpm: Double
    var fraction: Double
    var tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 10)
            Circle().trim(from: 0, to: max(0.02, (fraction * 50).rounded() / 50))
                .stroke(tint, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.3), value: (fraction * 50).rounded())
            Blades(rpm: reduceMotion ? 0 : rpm).padding(24)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Ventilador a \(rpm.rpmText) revoluciones por minuto")
    }
}

/// El giro lo hace Core Animation en el servidor de dibujo: la app no gasta CPU por fotograma.
private struct Blades: NSViewRepresentable {
    var rpm: Double
    func makeNSView(context: NSViewRepresentableContext<Blades>) -> BladesView { BladesView() }
    func updateNSView(_ view: BladesView, context: NSViewRepresentableContext<Blades>) { view.spin(rpm: rpm) }
}

private final class BladesView: NSView {
    private let rotor = CALayer()
    private let blades = CAShapeLayer()
    private let hub = CAShapeLayer()
    private var currentRPM = -1.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        let blade = CGMutablePath()
        blade.move(to: CGPoint(x: 0, y: -9))
        blade.addCurve(to: CGPoint(x: 30, y: -38), control1: CGPoint(x: 4, y: -24), control2: CGPoint(x: 16, y: -40))
        blade.addCurve(to: CGPoint(x: 8, y: -5), control1: CGPoint(x: 34, y: -28), control2: CGPoint(x: 22, y: -14))
        blade.closeSubpath()
        let all = CGMutablePath()
        for i in 0..<7 { all.addPath(blade, transform: CGAffineTransform(rotationAngle: Double(i) * 2 * .pi / 7)) }
        blades.path = all
        blades.lineWidth = 0.5
        hub.path = CGPath(ellipseIn: CGRect(x: -11, y: -11, width: 22, height: 22), transform: nil)
        rotor.addSublayer(blades)
        rotor.addSublayer(hub)
        layer?.addSublayer(rotor)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rotor.position = CGPoint(x: bounds.midX, y: bounds.midY)
        let scale = min(bounds.width, bounds.height) / 100
        for shape in [blades, hub] { shape.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale)) }
        CATransaction.commit()
    }

    override func updateLayer() {
        blades.fillColor = NSColor.labelColor.withAlphaComponent(0.22).cgColor
        blades.strokeColor = NSColor.labelColor.withAlphaComponent(0.45).cgColor
        hub.fillColor = NSColor.labelColor.withAlphaComponent(0.35).cgColor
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
        animation.toValue = angle - 2 * .pi
        animation.duration = 360 / (rpm / 4000 * 220)
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        rotor.add(animation, forKey: "spin")
    }
}
