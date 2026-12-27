import BrisaCore
import SwiftUI

struct SettingsView: View {
    @Environment(Monitor.self) private var monitor
    @State private var confirmForget = false
    @State private var showCurve = false

    var body: some View {
        @Bindable var monitor = monitor
        let control = monitor.control
        Form {
            Section("General") {
                Toggle("Abrir al iniciar sesión",
                       isOn: Binding(get: { control.opensAtLogin }, set: { control.setOpensAtLogin($0) }))
                Toggle("Avisarme de calor, de apps que no paran o si Brisa suelta el control", isOn: $monitor.notifies)
                if !monitor.notificationStatus.isEmpty {
                    Text(monitor.notificationStatus).foregroundStyle(.secondary)
                }
            }
            Section("Avanzado") {
                curve(monitor.mode == .system ? .smart : monitor.mode)
                Toggle(isOn: $monitor.usesLearning) {
                    Text("Aprender de este Mac")
                    Text(learning)
                }
                LabeledContent("Lo aprendido sobre este Mac") {
                    Button("Borrar…") { confirmForget = true }
                        .confirmationDialog("¿Borrar lo aprendido sobre este Mac?", isPresented: $confirmForget) {
                            Button("Borrar", role: .destructive) { monitor.forgetLearning() }
                        }
                }
                LabeledContent("Componente del ventilador") {
                    Button(control.installed ? "Reinstalar…" : "Instalar…") { control.install() }
                }
                if !control.installResult.isEmpty {
                    Text(control.installResult).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .buttonStyle(.glass)
        .frame(width: 520, height: 480)
    }

    private var learning: String {
        let model = monitor.model
        if model.isReady { return monitor.usesLearning ? "En uso en modo Auto" : "Listo, sin usar" }
        if model.progress < 1 { return "Recogiendo datos: \(Int(model.progress * 100)) %" }
        return "Los datos aún no bastan, no se usan"
    }

    private func curve(_ mode: Mode) -> some View {
        let curve = monitor.curve(for: mode)!
        return DisclosureGroup(isExpanded: $showCurve) {
            slider("Empieza a acelerar", curve.start, Curve.startRange) {
                monitor.setCurve(Curve(start: $0, full: curve.full), for: mode)
            }
            slider("Llega al máximo", curve.full, 45...Curve.maxFull) {
                monitor.setCurve(Curve(start: min(curve.start, $0 - 10), full: $0), for: mode)
            }
            Button("Restablecer") { monitor.setCurve(nil, for: mode) }
                .disabled(monitor.curves[mode] == nil)
        } label: {
            LabeledContent("Cuándo acelera (modo \(mode.title))") {
                Text("\(curve.start.degrees) a \(curve.full.degrees)")
            }
        }
    }

    private func slider(_ title: String, _ value: Double, _ range: ClosedRange<Double>, set: @escaping (Double) -> Void) -> some View {
        HStack {
            Text(title).frame(width: 140, alignment: .leading)
            Slider(value: Binding(get: { value }, set: { set($0.rounded()) }), in: range)
                .labelsHidden()
                .accessibilityLabel("\(title), modo \(monitor.mode.title)")
                .accessibilityValue(value.degrees)
            Text(value.degrees).monospacedDigit().frame(width: 44, alignment: .trailing)
        }
    }
}
