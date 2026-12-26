import BrisaCore
import Charts
import SwiftUI

enum Section_: String, CaseIterable, Identifiable {
    case now, history, brain, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .now: "Ahora"
        case .history: "Historial"
        case .brain: "Inteligencia"
        case .settings: "Ajustes"
        }
    }
    var icon: String {
        switch self {
        case .now: "waveform.path.ecg"
        case .history: "chart.xyaxis.line"
        case .brain: "sparkles"
        case .settings: "slider.horizontal.3"
        }
    }
}

struct MainView: View {
    @Environment(Monitor.self) private var monitor
    @State private var section: Section_? = .now
    /// Con la ventana cerrada, tapada del todo o la pantalla bloqueada no se dibuja nada que dependa de los sensores.
    @State private var onScreen = true

    var body: some View {
        NavigationSplitView {
            List(Section_.allCases, selection: $section) { item in
                Label(item.title, systemImage: item.icon).tag(item)
            }
            .navigationSplitViewColumnWidth(220)
            .safeAreaInset(edge: .bottom) {
                ControlPanel().frame(width: 190).padding(12)
            }
        } detail: {
            ScrollView {
                Group {
                    if !onScreen {
                        Color.clear
                    } else {
                        switch section ?? .now {
                        case .now: NowView()
                        case .history: HistoryView()
                        case .brain: BrainView()
                        case .settings: SettingsView()
                        }
                    }
                }
                .padding(16)
                .transition(.opacity.combined(with: .offset(y: 10)))
            }
            .background(Backdrop(tint: monitor.mode.tint))
            .animation(.smooth(duration: 0.4), value: section)
            .navigationTitle((section ?? .now).title)
            .toolbar {
                ToolbarItem(placement: .primaryAction) { ModePicker() }
            }
        }
        .frame(minWidth: 940, minHeight: 640)
        .task {
            // Si se abre con la pantalla bloqueada no llega ningún aviso: se comprueba al empezar.
            try? await Task.sleep(for: .seconds(2))
            if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true }) {
                onScreen = window.occlusionState.contains(.visible)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { note in
            guard let window = note.object as? NSWindow, window.identifier?.rawValue.hasPrefix("main") == true else { return }
            onScreen = window.occlusionState.contains(.visible)
        }
    }
}

struct ModePicker: View {
    @Environment(Monitor.self) private var monitor
    var body: some View {
        @Bindable var monitor = monitor
        Picker("Modo", selection: $monitor.mode.animation(.spring(duration: 0.45, bounce: 0.3))) {
            ForEach(Mode.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}

/// Lo que Brisa haría con el ventilador (todavía no lo hace).
@MainActor func proposal(_ decision: Decision?) -> String {
    switch decision?.command {
    case .target(let rpm): "\(rpm.rpmText) rpm"
    default: "Nada: manda macOS"
    }
}

struct NowView: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        if let s = monitor.snapshot {
            GlassEffectContainer(spacing: 4) {
                VStack(spacing: 14) {
                    HStack(spacing: 14) {
                        fanCard(s)
                        VStack(spacing: 14) {
                            temperatureCard(s)
                            HStack(spacing: 14) {
                                small("Punto caliente", s.cpuHottest.degrees)
                                small("Gráfica", s.gpu?.degrees ?? "—")
                                small("Batería", s.battery?.degrees ?? "—")
                            }
                        }
                    }
                    .frame(height: 360)
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Por qué").font(.headline)
                            Text(monitor.decision?.reason.text ?? "")
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(20).frame(maxHeight: .infinity, alignment: .top).card()
                        processCard
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            ContentUnavailableView("Sin datos de sensores", systemImage: "thermometer.medium.slash",
                                   description: Text("Brisa no puede leer el SMC de este Mac."))
        }
    }

    private func fanCard(_ s: Snapshot) -> some View {
        VStack(spacing: 10) {
            if let fan = s.fan {
                FanView(rpm: fan.rpm, fraction: (fan.rpm - fan.minRPM) / (fan.maxRPM - fan.minRPM), tint: monitor.mode.tint)
                    .frame(maxHeight: 210)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(fan.rpm.rpmText).font(.system(size: 44, weight: .bold)).monospacedDigit()
                    Text("rpm ahora").foregroundStyle(.secondary)
                }
                Text("\(monitor.control.active ? "Brisa pide" : "Brisa propondría"): \(proposal(monitor.decision))")
                    .font(.callout.weight(.semibold)).monospacedDigit()
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(monitor.mode.tint.opacity(0.22), in: .capsule)
            } else {
                Text("Este Mac no informa de ningún ventilador.")
            }
        }
        .padding(18)
        .frame(width: 340)
        .frame(maxHeight: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private func temperatureCard(_ s: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Procesador, media").foregroundStyle(.secondary)
            Text(s.cpuAverage.degrees).font(.system(size: 52, weight: .bold)).monospacedDigit()
            Chart(Array(monitor.history.enumerated()), id: \.offset) { index, value in
                let x = index + 60 - monitor.history.count
                AreaMark(x: .value("s", x), yStart: .value("base", 30), yEnd: .value("°C", value))
                    .foregroundStyle(monitor.mode.tint.opacity(0.18))
                LineMark(x: .value("s", x), y: .value("°C", value))
                    .foregroundStyle(monitor.mode.tint)
            }
            .chartXScale(domain: 0...59)
            .chartYScale(domain: 30...105)
            .chartXAxis(.hidden)
            .chartYAxis { AxisMarks(values: [40, 70, 100]) }
            .accessibilityLabel("Temperatura del procesador durante el último minuto")
            Text("Último minuto").font(.caption).foregroundStyle(.secondary)
        }
        .padding(20).frame(maxHeight: .infinity).card()
    }

    private func small(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.bold()).monospacedDigit()
        }
        .padding(14).card(18)
    }

    private var processCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lo que más usa el procesador").font(.headline)
            ForEach(monitor.processes) { p in
                HStack(spacing: 10) {
                    Text(p.name).lineLimit(1).frame(width: 130, alignment: .leading)
                    ProgressView(value: min(p.cpu, 100), total: 100).tint(monitor.mode.tint)
                    Text("\(Int(p.cpu.rounded())) %").monospacedDigit().frame(width: 52, alignment: .trailing)
                }
            }
        }
        .padding(20).frame(maxHeight: .infinity, alignment: .top).card()
    }
}

struct BrainView: View {
    @Environment(Monitor.self) private var monitor

    private let ideas: [(String, String, String)] = [
        ("Se anticipa", "chart.line.uptrend.xyaxis", "Mira lo rápido que sube la temperatura y la carga del procesador, no solo los grados."),
        ("Entiende el momento", "moon.stars", "Menos ruido con el micrófono en uso y de noche. Más aire si la batería se calienta al cargar."),
        ("Cambia con suavidad", "wind", "Sube como máximo 600 rpm por segundo y baja más despacio, para que no se note."),
        ("Protecciones", "checkmark.shield", "A 95° en cualquier punto, máximo aire. Sin datos fiables, el control queda en macOS."),
    ]

    var body: some View {
        GlassEffectContainer(spacing: 4) {
            VStack(spacing: 14) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 14) {
                    ForEach(ideas, id: \.0) { title, icon, text in
                        VStack(alignment: .leading, spacing: 8) {
                            Label(title, systemImage: icon).font(.headline)
                            Text(text).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(20).frame(height: 130, alignment: .top).card()
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Curvas de cada modo").font(.headline)
                    Chart {
                        ForEach(Mode.allCases.filter { $0.defaultCurve != nil }) { mode in
                            let curve = monitor.curve(for: mode)!
                            ForEach([30, curve.start, curve.full, 105], id: \.self) { temp in
                                LineMark(x: .value("°C", temp),
                                         y: .value("Ventilador", min(100, max(0, (temp - curve.start) / (curve.full - curve.start) * 100))))
                                    .foregroundStyle(by: .value("Modo", mode.title))
                                    .lineStyle(StrokeStyle(lineWidth: mode == monitor.mode ? 4 : 2))
                            }
                        }
                        if let t = monitor.snapshot?.cpuAverage {
                            RuleMark(x: .value("Ahora", t))
                                .foregroundStyle(.secondary)
                                .lineStyle(StrokeStyle(dash: [4, 4]))
                                .annotation(position: .top, alignment: .leading) { Text("ahora \(t.degrees)").font(.caption) }
                        }
                    }
                    .chartForegroundStyleScale(["Inteligente": Color.cyan, "Silencio": .indigo, "Potencia": .orange])
                    .chartXScale(domain: 30...105)
                    .chartYScale(domain: 0...105)
                    .chartXAxisLabel("Temperatura media (°C)")
                    .chartYAxisLabel("Ventilador (%)")
                    .frame(height: 220)
                }
                .padding(20).card()
                learningCard
            }
        }
    }

    private var learningCard: some View {
        let model = monitor.model
        return VStack(alignment: .leading, spacing: 8) {
            Label("Aprende tu Mac", systemImage: "brain").font(.headline)
            if model.coefficients != nil {
                Text("Ya tengo una estimación de cómo se enfría tu Mac y la uso, con margen limitado, en modo Inteligente.")
                if let fan = model.fanNeeded(toHold: 72, load: 0.5) {
                    Text("Ejemplo: con el procesador al 50 %, mantener 72° pide el ventilador al \(Int((fan * 100).rounded())) %.")
                        .foregroundStyle(.secondary)
                }
            } else if model.progress < 1 {
                Text("Recogiendo datos de tu uso normal. Se quedan en este Mac.")
                Text("Hacen falta una hora de uso y unos diez minutos de trabajo intenso.").foregroundStyle(.secondary)
                ProgressView(value: model.progress) { Text("\(Int(model.progress * 100)) %").font(.caption) }
            } else {
                Text("Tengo datos, pero aún no explican bien cómo se calienta tu Mac, así que no los uso.")
            }
        }
        .padding(20).card()
    }
}

struct MenuView: View {
    @Environment(Monitor.self) private var monitor
    var open: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: 4) {
            VStack(spacing: 12) {
                HStack {
                    Text("Brisa").font(.headline)
                    Spacer()
                }
                ControlPanel().padding(14).card(18)
                HStack {
                    reading("Procesador", monitor.snapshot?.cpuAverage.degrees ?? "—")
                    reading("Ventilador", monitor.snapshot?.fan?.rpm.rpmText ?? "—")
                }
                .padding(14).card(18)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    ForEach(Mode.allCases) { mode in
                        Button {
                            withAnimation(.spring(duration: 0.45, bounce: 0.3)) { monitor.mode = mode }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mode.title).font(.callout.weight(.semibold))
                                Text(mode.hint).font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(monitor.mode == mode ? .regular.tint(mode.tint.opacity(0.5)).interactive() : .regular.interactive(),
                                     in: .rect(cornerRadius: 18))
                        .accessibilityAddTraits(monitor.mode == mode ? .isSelected : [])
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(monitor.control.active ? "Pide" : "Propondría"): \(proposal(monitor.decision))").font(.callout.weight(.semibold)).monospacedDigit()
                    Text(monitor.decision?.reason.text ?? "").font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                .padding(14).card(18)
                HStack {
                    Button("Abrir Brisa", action: open)
                    Spacer()
                    Button("Salir") { NSApp.terminate(nil) }
                }
                .buttonStyle(.glass)
            }
            .padding(14)
        }
        .frame(width: 320)
    }

    private func reading(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(size: 34, weight: .bold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ControlPanel: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let control = monitor.control
        VStack(alignment: .leading, spacing: 8) {
            if control.installed {
                Toggle("Controlar ventilador", isOn: Binding(get: { control.enabled }, set: { monitor.setControl($0) }))
                    .toggleStyle(.switch)
                Text(control.status).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Abrir al iniciar sesión", isOn: Binding(get: { control.opensAtLogin }, set: { control.setOpensAtLogin($0) }))
                    .toggleStyle(.checkbox).font(.caption)
            } else {
                Label("Solo lectura", systemImage: "eye").font(.callout)
                Text("Para controlar el ventilador, instala el componente. macOS pedirá tu contraseña.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Instalar…") { control.install() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HistoryView: View {
    @Environment(Monitor.self) private var monitor
    @State private var hours = 1

    var body: some View {
        let since = Date().addingTimeInterval(Double(-hours) * 3600)
        let data = monitor.minutes.filter { $0.date >= since }
        VStack(spacing: 14) {
            Picker("Periodo", selection: $hours) {
                Text("1 hora").tag(1)
                Text("6 horas").tag(6)
                Text("24 horas").tag(24)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 300)
            if data.count < 2 {
                ContentUnavailableView("Aún no hay historial", systemImage: "clock",
                                       description: Text("Se guarda un punto por minuto mientras Brisa está abierta."))
            } else {
                chart("Temperatura media del procesador (°C)", data, { $0.temp }, .orange)
                chart("Ventilador (rpm)", data, { $0.rpm }, .cyan)
            }
        }
    }

    private func chart(_ title: String, _ data: [Minute], _ value: @escaping (Minute) -> Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            // Un hueco de más de dos minutos (reposo) corta la línea.
            Chart(Array(segments(data).enumerated()), id: \.offset) { index, segment in
                ForEach(segment) { m in
                    LineMark(x: .value("Hora", m.date), y: .value(title, value(m)), series: .value("Tramo", index))
                        .foregroundStyle(color)
                }
            }
            .frame(height: 190)
        }
        .padding(20).card()
    }

    private func segments(_ data: [Minute]) -> [[Minute]] {
        data.reduce(into: [[Minute]]()) { result, minute in
            if let last = result.last?.last, minute.date.timeIntervalSince(last.date) < 120 {
                result[result.count - 1].append(minute)
            } else {
                result.append([minute])
            }
        }
    }
}

struct SettingsView: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        @Bindable var monitor = monitor
        VStack(spacing: 14) {
            ForEach(Mode.allCases.filter { $0.defaultCurve != nil }) { mode in
                curveCard(mode)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Comportamiento").font(.headline)
                Picker("En batería, el modo Inteligente usa", selection: $monitor.batteryRule) {
                    ForEach(BatteryRule.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Usar lo aprendido en modo Inteligente", isOn: $monitor.usesLearning)
                Toggle("Avisarme si hay 95° o Brisa suelta el control", isOn: $monitor.notifies)
                if monitor.notifies {
                    HStack {
                        Button("Probar aviso") { monitor.testNotification() }
                        Text(monitor.notificationStatus).font(.callout).foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Button("Olvidar lo aprendido") { monitor.forgetLearning() }
                    Button(monitor.control.installed ? "Reinstalar componente" : "Instalar componente") {
                        monitor.control.install()
                    }
                }
                if !monitor.control.installResult.isEmpty {
                    Text(monitor.control.installResult).font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(20).card()
        }
    }

    private func curveCard(_ mode: Mode) -> some View {
        let curve = monitor.curve(for: mode)!
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(mode.title).font(.headline)
                Spacer()
                Button("Restablecer") { monitor.setCurve(nil, for: mode) }
                    .disabled(monitor.curves[mode] == nil)
            }
            slider("Empieza a acelerar", curve.start, Curve.startRange) {
                monitor.setCurve(Curve(start: $0, full: curve.full), for: mode)
            }
            slider("Llega al máximo", curve.full, 45...Curve.maxFull) {
                monitor.setCurve(Curve(start: min(curve.start, $0 - 10), full: $0), for: mode)
            }
        }
        .padding(20).card()
    }

    private func slider(_ title: String, _ value: Double, _ range: ClosedRange<Double>, set: @escaping (Double) -> Void) -> some View {
        HStack {
            Text(title).frame(width: 150, alignment: .leading)
            Slider(value: Binding(get: { value }, set: { set($0.rounded()) }), in: range)
                .accessibilityLabel(title)
            Text(value.degrees).monospacedDigit().frame(width: 44, alignment: .trailing)
        }
    }
}
