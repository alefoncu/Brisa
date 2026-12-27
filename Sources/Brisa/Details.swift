import BrisaCore
import SwiftUI

/// Lo que se abre al pulsar cada uno de los tres datos.
enum Detail {
    case temperatures, scanner, processes

    var title: String {
        switch self {
        case .temperatures: "Temperaturas"
        case .scanner: "Escáner térmico"
        case .processes: "Procesador"
        }
    }
    var help: String {
        switch self {
        case .temperatures: "Ver la temperatura de cada componente"
        case .scanner: "Ver el Mac por dentro"
        case .processes: "Ver qué está cargando el procesador"
        }
    }
}

struct DetailView: View {
    var detail: Detail
    var compact = false
    var margin: CGFloat = 0
    var back: () -> Void
    /// La pieza abierta en el escáner: mientras la haya, Escape la cierra a ella y no la vista.
    @State private var piece: Piece?

    var body: some View {
        ScrollView {
            Group {
                switch detail {
                case .temperatures: TemperaturesView()
                case .scanner: ScannerView(compact: compact, selected: $piece)
                case .processes: ProcessesView()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, margin).padding(.bottom, margin).padding(.top, 6)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        // La cabecera se queda arriba; lo que sube se desvanece por detrás.
        .safeAreaBar(edge: .top) {
            HStack(spacing: 10) {
                Button(action: back) { Label("Atrás", systemImage: "chevron.left") }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .keyboardShortcut(piece == nil ? .cancelAction : nil)
                Text(detail.title).font(.title2).bold()
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, margin).padding(.vertical, 8)
        }
    }
}

private extension SensorGroup.Part {
    var title: String {
        switch self {
        case .cpu: "Procesador"
        case .gpu: "Gráfica"
        case .ssd: "Disco SSD"
        case .charger: "Cargador"
        case .wifi: "Wi-Fi"
        case .battery: "Batería"
        }
    }
}

private extension View {
    func card() -> some View {
        padding(12).frame(maxWidth: .infinity, alignment: .leading).glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}

private struct Bar: View {
    var fraction: Double
    var color: Color
    var body: some View {
        GeometryReader { geo in
            Capsule().fill(.quaternary)
            Capsule().fill(color).frame(width: max(6, geo.size.width * min(1, max(0, fraction))))
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

// MARK: - Temperaturas

private struct TemperaturesView: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.colorScheme) private var colorScheme
    @State private var groups: [SensorGroup] = []
    @State private var open: Set<SensorGroup.Part> = []

    var body: some View {
        GlassEffectContainer(spacing: 4) {
            VStack(spacing: 10) {
                ForEach(groups.sorted { $0.average > $1.average }) { row($0) }
                if groups.isEmpty { Text("No puedo leer los sensores.").foregroundStyle(.secondary) }
            }
        }
        .task {
            while !Task.isCancelled {
                groups = monitor.parts()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func row(_ group: SensorGroup) -> some View {
        let expanded = open.contains(group.part)
        let count = group.sensors.count == 1 ? "1 sensor" : "\(group.sensors.count) sensores"
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(Motion.change) { open.formSymmetricDifference([group.part]) }
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(group.part.title).font(.headline)
                        Text(count).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(group.average.degrees).font(.title3).bold().monospacedDigit()
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                    }
                    Bar(fraction: (group.average - 34) / 61, color: infrared(group.average, light: colorScheme == .light, battery: group.part == .battery))
                    if group.sensors.count > 1 {
                        Text("Punto más caliente \(group.hottest.degrees)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .accessibilityValue(expanded ? "desplegado" : "plegado")
            if expanded {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 6)], spacing: 6) {
                    ForEach(group.sensors) { sensor in
                        HStack(spacing: 4) {
                            Circle().fill(infrared(sensor.temp, light: colorScheme == .light, battery: group.part == .battery)).frame(width: 7, height: 7).accessibilityHidden(true)
                            Text(sensor.id).foregroundStyle(.secondary)
                            Text(sensor.temp.degrees)
                        }
                        .font(.caption).monospacedDigit()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .transition(.opacity)
            }
        }
        .card()
    }
}

// MARK: - Procesos

private struct ProcessesView: View {
    @Environment(Monitor.self) private var monitor
    @State private var processes: [ProcessUsage]?
    private let cores = Double(ProcessInfo.processInfo.activeProcessorCount)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 16) {
                total("Procesador", monitor.context.cpuLoad, .purple)
                total("Gráfica", monitor.context.gpuLoad, .cyan)
            }
            .card()
            Text("Lo que más lo carga ahora · % de todo el Mac").font(.callout).foregroundStyle(.secondary)
            if let processes {
                if processes.isEmpty {
                    Text("Nada destaca: el Mac está en calma.").card()
                } else {
                    VStack(spacing: 12) {
                        ForEach(processes) { row($0, max: processes[0].cpu) }
                    }
                    .card()
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .task {
            while !Task.isCancelled {
                processes = await Task.detached { ProcessUsage.top(8) }.value
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func total(_ title: String, _ load: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text("\(Int((load * 100).rounded())) %").font(.title).bold().monospacedDigit()
            Bar(fraction: load, color: color)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ process: ProcessUsage, max: Double) -> some View {
        let share = process.cpu / cores
        return HStack(spacing: 10) {
            Group {
                if let path = process.appPath {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable()
                } else {
                    Image(systemName: "gearshape").foregroundStyle(.secondary)
                }
            }
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(friendly(process.name)).lineLimit(1)
                    if process.count > 1 {
                        Text("\(process.count) procesos").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Text(share < 1 ? "<1 %" : "\(Int(share.rounded())) %").bold().monospacedDigit()
                }
                Bar(fraction: process.cpu / max, color: .purple)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Nombres del sistema que no dicen nada a quien no los conoce.
    private func friendly(_ name: String) -> String {
        switch name {
        case "WindowServer": "Dibujar la pantalla (WindowServer)"
        case "kernel_task": "Sistema (kernel_task)"
        case "com.apple.WebKit.WebContent": "Páginas web de Safari"
        case "mds_stores", "mds", "mdworker_shared": "Indexado de Spotlight (\(name))"
        case "photoanalysisd": "Análisis de fotos"
        default: name
        }
    }
}
