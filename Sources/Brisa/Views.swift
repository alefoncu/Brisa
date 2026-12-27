import BrisaCore
import Charts
import SwiftUI

/// Estado, temperatura y quién manda: lo primero que se lee, igual en la ventana y en la barra de menús.
struct StatusHeader: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.colorScheme) private var colorScheme
    var large = false

    var body: some View {
        if let s = monitor.snapshot {
            if large {
                VStack(spacing: 10) {
                    dial(s, size: 230)
                    state
                    owner
                }
            } else {
                HStack(spacing: 14) {
                    dial(s, size: 112)
                    VStack(alignment: .leading, spacing: 6) {
                        state
                        owner
                    }
                    Spacer(minLength: 0)
                }
            }
        } else {
            Label("No puedo leer los sensores. Manda macOS.", systemImage: "thermometer.medium.slash")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func dial(_ s: Snapshot, size: CGFloat) -> some View {
        let fraction = s.fan.map { ($0.rpm - $0.minRPM) / ($0.maxRPM - $0.minRPM) } ?? 0
        return FanDial(rpm: s.fan?.rpm ?? 0, fraction: fraction, tint: monitor.heat.color, width: size / 20) {
            Text(s.cpuAverage.degrees)
                .font(.system(size: size * 0.29, weight: .bold, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText(value: s.cpuAverage))
                .shadow(color: colorScheme == .dark ? Color(nsColor: .windowBackgroundColor) : .clear, radius: 8)
                .accessibilityLabel("Procesador a \(s.cpuAverage.degrees)")
        }
        .frame(width: size, height: size)
        .background { Color.clear.glassEffect(.regular, in: .circle) }
    }

    private var state: some View {
        Text(monitor.heat.title)
            .font(large ? .title2 : .headline).bold()
            .padding(.horizontal, 14).padding(.vertical, 5)
            .glassEffect(.regular.tint(monitor.heat.color.opacity(0.35)), in: .capsule)
            .contentTransition(.opacity)
            .animation(Motion.change, value: monitor.heat)
    }

    @ViewBuilder private var owner: some View {
        if !monitor.control.active {
            Text("Lo controla macOS").font(.callout).foregroundStyle(.secondary)
        }
    }
}

/// Un halo del color del estado: se nota de un vistazo si algo cambia.
struct Glow: View {
    /// Detrás del escáner, casi nada: el color ya lo ponen las piezas.
    var quiet = false
    @Environment(Monitor.self) private var monitor
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        let color = monitor.heat.color
        let strength = colorScheme == .dark ? 0.28 : quiet ? 0.08 : 0.16
        LinearGradient(colors: [color.opacity(strength), color.opacity(strength / 5), .clear], startPoint: .top, endPoint: .bottom)
            .animation(.easeInOut(duration: 0.8), value: monitor.heat)
            .ignoresSafeArea()
    }
}

/// Los tres datos que acompañan al estado, y qué está haciendo el ventilador.
struct Readings: View {
    @Environment(Monitor.self) private var monitor
    @Binding var detail: Detail?

    var body: some View {
        VStack(spacing: 8) {
            GlassEffectContainer(spacing: 4) {
            HStack(spacing: 8) {
                tile(.temperatures, "Punto caliente", "flame.fill", monitor.heat.color, monitor.snapshot?.hottest.degrees)
                tile(.scanner, monitor.snapshot?.fan.map { "Ventilador \($0.word)" } ?? "Ventilador", "fan.fill", .cyan, monitor.snapshot?.fan.map { "\($0.rpm.rpmText) rpm" })
                tile(.processes, "Procesador", "cpu.fill", .purple, "\(Int((monitor.context.cpuLoad * 100).rounded())) %")
            }
            }
            if monitor.control.enabled, let reason = monitor.decision?.reason {
                Text(reason.text).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .animation(Motion.change, value: reason)
            }
        }
    }

    private func tile(_ target: Detail, _ title: String, _ icon: String, _ color: Color, _ value: String?) -> some View {
        Button { detail = target } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.title3).foregroundStyle(color.gradient).accessibilityHidden(true)
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(value ?? "—").font(.headline).monospacedDigit()
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .contentShape(.rect(cornerRadius: 14))
            .overlay(alignment: .topTrailing) {
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                    .padding(6).accessibilityHidden(true)
            }
        }
        .buttonStyle(PressStyle(glass: color, lifts: true))
        .help(target.help)
        .accessibilityHint(target.help)
    }
}

/// Temperatura media de la última hora, minuto a minuto.
struct HourChart: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let now = Date()
        let data = monitor.minutes.filter { $0.date >= now.addingTimeInterval(-3600) }
        // Un hueco de más de dos minutos (reposo) corta la línea.
        var segment = 0
        let points = data.enumerated().map { i, m in
            if i > 0, m.date.timeIntervalSince(data[i - 1].date) > 120 { segment += 1 }
            return (minute: m, segment: segment)
        }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Última hora").font(.headline)
                Spacer()
                if let peak = monitor.lastHourPeak {
                    Text("punto más caliente \(peak.degrees)").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Chart {
                // Sin datos (reposo o app cerrada): línea de puntos.
                ForEach(points.indices.dropFirst().filter { points[$0].segment != points[$0 - 1].segment }, id: \.self) { i in
                    ForEach([points[i - 1].minute, points[i].minute]) { m in
                        LineMark(x: .value("Hora", m.date), y: .value("Temperatura", m.temp),
                                 series: .value("Tramo", "hueco \(i)"))
                            .foregroundStyle(.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 4]))
                    }
                }
                ForEach(points, id: \.minute.id) { p in
                AreaMark(x: .value("Hora", p.minute.date), yStart: .value("Base", 30), yEnd: .value("Temperatura", p.minute.temp),
                         series: .value("Tramo", p.segment))
                    .foregroundStyle(LinearGradient(colors: [.orange.opacity(0.4), .cyan.opacity(0.05)],
                                                    startPoint: .top, endPoint: .bottom))
                    .alignsMarkStylesWithPlotArea()
                LineMark(x: .value("Hora", p.minute.date), y: .value("Temperatura", p.minute.temp),
                         series: .value("Tramo", p.segment))
                    // El color va con la temperatura del eje, no con la altura de cada tramo: naranja desde 80°, azul por debajo de 55°.
                    .foregroundStyle(LinearGradient(stops: [.init(color: .orange, location: (105.0 - 80) / 75), .init(color: .cyan, location: (105.0 - 55) / 75)],
                                                    startPoint: .top, endPoint: .bottom))
                    .alignsMarkStylesWithPlotArea()
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                }
            }
            .chartXScale(domain: now.addingTimeInterval(-3600)...now)
            .chartYScale(domain: 30...105)
            .chartYAxis { AxisMarks(values: [40, 70, 100]) }
            .chartXAxis { AxisMarks(preset: .aligned, values: .automatic(desiredCount: 3)) }
            .frame(height: 90)
            .accessibilityLabel("Temperatura media del procesador en la última hora")
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}

/// Selector de modo propio: la marca se desliza hasta la opción elegida (el de macOS salta).
struct ModePicker: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var space

    var body: some View {
        let installed = monitor.control.installed
        HStack(spacing: 0) {
            ForEach(Mode.allCases) { segment($0) }
        }
        .padding(3)
        .glassEffect(.regular, in: .capsule)
        // Por valor, para que también se deslice al elegir desde la Touch Bar.
        .animation(reduceMotion ? nil : Motion.change, value: monitor.selected)
        .opacity(installed ? 1 : 0.5)
        .disabled(!installed)
        // Para VoiceOver sigue siendo un selector normal.
        .accessibilityRepresentation {
            Picker("Modo", selection: Binding(get: { monitor.selected }, set: { monitor.select($0) })) {
                ForEach(Mode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .disabled(!installed)
        }
    }

    private func segment(_ mode: Mode) -> some View {
        let on = monitor.selected == mode
        return Button { monitor.select(mode) } label: {
            Text(mode.title)
                .fontWeight(.medium)
                .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity, minHeight: 28)
                .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .background {
            if on { Capsule().fill(Color.accentColor).matchedGeometryEffect(id: "marca", in: space) }
        }
    }
}

/// Solo aparece si hay algo que saber o que hacer.
struct Notice: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Entra y sale fundiéndose; el resto se aparta con suavidad.
        GlassEffectContainer { content }
            .animation(Motion.change, value: kind)
    }

    private var kind: Int {
        let control = monitor.control
        if !control.installed { return 1 }
        if control.problem != nil { return 2 }
        if control.outdated { return 3 }
        return monitor.heat != .good && cause != nil ? 4 : 0
    }

    private var cause: ProcessUsage? { monitor.processes.first { $0.cpu >= 100 && !$0.isSystem } }

    @ViewBuilder private var content: some View {
        let control = monitor.control
        if !control.installed {
            box(.secondary) {
                Text("Para controlar el ventilador, instala el componente. macOS pedirá tu contraseña.")
                Button("Instalar…") { control.install() }
                if !control.installResult.isEmpty { Text(control.installResult) }
            }
        } else if let problem = control.problem {
            box(.orange) {
                Text(problem)
                Button("Reintentar") { monitor.select(monitor.mode) }
            }
        } else if control.outdated {
            box(.secondary) {
                Text("El componente del ventilador es de una versión anterior. Reinstálalo: macOS pedirá tu contraseña.")
                Button("Reinstalar…") { control.install() }
                if !control.installResult.isEmpty { Text(control.installResult) }
            }
        } else if monitor.heat != .good, let cause {
            box(monitor.heat.color) { Text("Lo provoca **\(cause.name)**") }
        }
    }

    private func box(_ color: Color, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .buttonStyle(.borderedProminent)
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .glassEffect(.regular.tint(color.opacity(0.25)), in: .rect(cornerRadius: 16))
            .glassEffectTransition(reduceMotion ? .identity : .materialize)
    }
}

struct MainView: View {
    @Environment(Monitor.self) private var monitor
    /// Con la ventana cerrada, tapada del todo o la pantalla bloqueada no se dibuja nada que dependa de los sensores.
    @State private var onScreen = true
    @Environment(Screen.self) private var screen

    var body: some View {
        ZStack(alignment: .top) {
            if onScreen, let shown = screen.detail {
                DetailView(detail: shown, margin: 20) { screen.detail = nil }
                    .id(shown)
                    .enters(from: 24)
            } else if onScreen {
                ScrollView {
                VStack(spacing: 16) {
                    StatusHeader(large: true)
                    Readings(detail: Bindable(screen).detail)
                    ModePicker()
                    Notice()
                    HourChart()
                    // Cuando hace calor ya lo dice el aviso de arriba.
                    if monitor.heat == .good, let top = monitor.processes.first {
                        HStack {
                            Text("Lo que más usa el procesador").foregroundStyle(.secondary)
                            Spacer()
                            Text(top.name).lineLimit(1)
                        }
                        .font(.callout)
                    }
                }
                .padding(24)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
                .enters(from: -24)
            }
        }
        .animation(Motion.change, value: screen.detail)
        // El escáner necesita sitio: la ventana se ensancha mientras está abierto.
        .frame(width: screen.detail == .scanner ? 560 : 420, height: 720)
        .containerBackground(for: .window) {
            ZStack {
                Rectangle().fill(.thinMaterial)
                // El fondo de la ventana no hereda el entorno de la vista: hay que dárselo.
                Glow(quiet: screen.detail == .scanner).environment(monitor)
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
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

struct MenuView: View {
    var open: () -> Void
    var settings: () -> Void
    @Environment(Screen.self) private var screen
    @Environment(\.colorScheme) private var colorScheme

    /// En claro, el material del popover deja pasar demasiado el fondo y el texto gris se pierde.
    private func backdrop(quiet: Bool) -> some View {
        ZStack {
            if colorScheme == .light { Color(nsColor: .windowBackgroundColor).opacity(0.65) }
            Glow(quiet: quiet)
        }
        .ignoresSafeArea()
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let shown = screen.detail {
                DetailView(detail: shown, compact: true, margin: 16) { screen.detail = nil }
                // El escáner necesita más ancho para que las cifras y los nombres se lean.
                .frame(width: shown == .scanner ? 440 : 360, height: 560)
                .background(backdrop(quiet: shown == .scanner))
                .id(shown)
                .enters(from: 24)
            } else {
                summary.enters(from: -24)
            }
        }
        .animation(Motion.change, value: screen.detail)
    }

    private var summary: some View {
        VStack(spacing: 14) {
            StatusHeader()
            Readings(detail: Bindable(screen).detail)
            Notice()
            ModePicker()
            GlassEffectContainer(spacing: 4) {
                HStack {
                    Button("Abrir Brisa", action: open)
                    Spacer()
                    Button("Ajustes…", action: settings)
                    Spacer()
                    Button("Salir") { NSApp.terminate(nil) }
                }
                .buttonStyle(.glass)
                .controlSize(.small)
            }
        }
        .padding(16)
        .frame(width: 330)
        .background(backdrop(quiet: false))
    }
}
