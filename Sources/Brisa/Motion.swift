import SwiftUI

/// Las animaciones de Brisa, en un sitio: cortas, y con rebote solo en el desplegable del escáner. Con «Reducir movimiento» solo se funde.
/// Solo se anima lo que provoca el usuario o un cambio de estado, nunca las lecturas: animar las cifras
/// cada segundo multiplicaba por cinco el gasto de CPU.
enum Motion {
    static let press = Animation.snappy(duration: 0.18)
    static let change = Animation.smooth(duration: 0.3)
    static let pop = Animation.spring(response: 0.32, dampingFraction: 0.72)
}

/// Al pulsar, el botón se hunde un poco; con `lifts`, además asoma al pasar el ratón.
/// Con `glass`, la escala envuelve también al cristal, no solo a lo de dentro.
struct PressStyle: ButtonStyle {
    var glass: Color?
    var lifts = false

    func makeBody(configuration: Configuration) -> some View {
        PressBody(configuration: configuration, style: self)
    }

    private struct PressBody: View {
        let configuration: Configuration
        let style: PressStyle
        @State private var hovering = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let pressed = configuration.isPressed
            Group {
                if let tint = style.glass {
                    configuration.label
                        .glassEffect(.regular.tint(tint.opacity(hovering ? 0.24 : 0.14)).interactive(!reduceMotion), in: .rect(cornerRadius: 16))
                } else {
                    configuration.label.opacity(pressed ? 0.7 : 1)
                }
            }
            .scaleEffect(reduceMotion ? 1 : pressed && style.glass == nil ? 0.96 : hovering ? 1.02 : 1)
            .animation(Motion.press, value: pressed)
            .animation(Motion.press, value: hovering)
            .onHover { hovering = style.lifts && $0 }
        }
    }
}

/// La vista que llega entra desde un lado; la que se va desaparece sin más, para no solaparse.
private struct Enter: ViewModifier {
    var x: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.transition(.asymmetric(insertion: .offset(x: reduceMotion ? 0 : x).combined(with: .opacity),
                                       removal: .identity))
    }
}

extension View {
    func enters(from x: CGFloat) -> some View { modifier(Enter(x: x)) }
}
