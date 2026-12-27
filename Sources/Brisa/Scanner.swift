import BrisaCore
import SwiftUI

/// Piezas del esquema, en un plano de 760 × 566 (el Mac visto desde arriba, sin teclado).
/// Las coordenadas parten del borde de la carcasa; por encima quedan 38 puntos para el aire que sale.
/// No van a escala: las piezas están agrandadas para que cada una lleve dentro su lectura.
enum Piece: CaseIterable {
    case fan, cpu, gpu, charger, ssd, wifi, battery

    static let plane = CGSize(width: 760, height: 566)
    static let top: CGFloat = 38
    static let fanCenter = CGPoint(x: 215, y: 142)
    /// Las celdas de la batería; la primera es la del centro, la que lleva la cifra.
    static let cells = [(248, 240, 264, 124), (108, 240, 134, 124), (518, 240, 134, 124),
                        (108, 370, 134, 134), (518, 370, 134, 134)].map { CGRect(x: $0.0, y: $0.1, width: $0.2, height: $0.3) }

    var rect: CGRect {
        switch self {
        case .fan: CGRect(x: 139, y: 66, width: 152, height: 152)
        case .cpu: CGRect(x: 320, y: 92, width: 100, height: 104)
        case .gpu: CGRect(x: 424, y: 92, width: 100, height: 104)
        case .charger: CGRect(x: 32, y: 96, width: 88, height: 96)
        case .ssd: CGRect(x: 568, y: 96, width: 78, height: 96)
        case .wifi: CGRect(x: 656, y: 96, width: 78, height: 96)
        case .battery: Self.cells[0]
        }
    }
    /// Todo lo que se puede pulsar y se ilumina: la batería son todas sus celdas.
    var areas: [CGRect] { self == .battery ? Self.cells : [rect] }
    var radius: CGFloat {
        switch self {
        case .fan: rect.width / 2
        case .cpu, .gpu: 9
        default: 12
        }
    }
    var title: String {
        switch self {
        case .fan: "Ventilador"
        case .cpu: "Procesador"
        case .gpu: "Gráfica"
        case .charger: "Cargador"
        case .ssd: "SSD"
        case .wifi: "Wi-Fi"
        case .battery: "Batería"
        }
    }
    /// En el popover no cabe el nombre entero del chip.
    var shortTitle: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        default: title
        }
    }
    var part: SensorGroup.Part? {
        switch self {
        case .fan: nil
        case .cpu: .cpu
        case .gpu: .gpu
        case .charger: .charger
        case .ssd: .ssd
        case .wifi: .wifi
        case .battery: .battery
        }
    }
    var feminine: Bool { self == .gpu || self == .battery }
    var about: String {
        switch self {
        case .fan: "Saca el calor del chip y lo expulsa junto a la bisagra."
        case .cpu: "Lo que más calienta. Sube al exportar, compilar o abrir muchas cosas."
        case .gpu: "Trabaja en vídeo, juegos y 3D. Comparte chip con el procesador."
        case .charger: "El circuito que reparte la corriente. Sube mientras carga."
        case .ssd: "Donde se guardan tus archivos. Sube al copiar cosas grandes."
        case .wifi: "Red y Bluetooth. Sube con descargas y videollamadas largas."
        case .battery: "Lo que peor lleva el calor: a la larga le quita capacidad."
        }
    }
    /// Qué hacer cuando está templada o caliente.
    var advice: String {
        switch self {
        case .fan: ""
        case .cpu: "Es normal con trabajo pesado."
        case .gpu: "Si no la necesitas, cierra juegos o vídeos."
        case .charger: "Bajará al terminar de cargar."
        case .ssd: "Bajará al terminar la copia."
        case .wifi: "Bajará al terminar la descarga."
        case .battery: "Deja libres las rejillas y evita la cama o el sol."
        }
    }
}

extension Level {
    var color: Color {
        switch self {
        case .normal: .green
        case .warm: .orange
        case .hot: .red
        }
    }
    /// Para puntos y bordes: sobre blanco, el naranja y el rojo del sistema se quedan cortos.
    func tint(light: Bool) -> Color {
        guard light, self != .normal else { return color }
        return infrared(self == .warm ? 76 : 95, light: true)
    }
    func word(feminine: Bool) -> String {
        switch self {
        case .normal: "Normal"
        case .warm: feminine ? "Templada" : "Templado"
        case .hot: "Caliente"
        }
    }
}

// MARK: - Color y mapa de calor

/// La única escala de temperatura de Brisa: de azul (34°) a rojo (95°).
private let palette: [(t: Double, r: Double, g: Double, b: Double)] = [
    (34, 31, 95, 208), (47, 53, 198, 232), (62, 255, 214, 10), (76, 255, 106, 0), (95, 255, 45, 32),
]

/// La misma escala para el modo claro: tonos vivos que aguantan sobre blanco, con verde y ámbar propios
/// porque mezclando cian con amarillo oscurecido salían grises y mostazas.
private let lightPalette: [(t: Double, r: Double, g: Double, b: Double)] = [
    (34, 10, 102, 235), (46, 0, 160, 214), (54, 18, 166, 90), (64, 238, 172, 0), (76, 244, 106, 10), (95, 220, 32, 36),
]

private func rgb(_ temp: Double, _ palette: [(t: Double, r: Double, g: Double, b: Double)]) -> (Double, Double, Double) {
    let t = min(95, max(34, temp))
    let i = max(1, palette.firstIndex { $0.t >= t } ?? palette.count - 1)
    let (a, b) = (palette[i - 1], palette[i])
    let k = (t - a.t) / (b.t - a.t)
    return (a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k)
}

/// La batería aguanta mucho menos que un chip: en la escala común sería siempre azul. Usa los mismos colores
/// puestos sobre sus límites: verde en lo normal, naranja desde 35° y rojo a los 40°.
private func batteryScale(_ temp: Double) -> Double {
    let points: [(Double, Double)] = [(25, 34), (30, 46), (33, 54), (34.4, 58), (34.5, 76), (40, 95)]
    let i = max(1, points.firstIndex { $0.0 >= temp } ?? points.count - 1)
    let (a, b) = (points[i - 1], points[i])
    return a.1 + (b.1 - a.1) * min(1, max(0, (temp - a.0) / (b.0 - a.0)))
}

func infrared(_ temp: Double, light: Bool = false, battery: Bool = false) -> Color {
    let c = rgb(battery ? batteryScale(temp) : temp, light ? lightPalette : palette)
    return Color(red: c.0 / 255, green: c.1 / 255, blue: c.2 / 255)
}

// MARK: - Dibujo

/// Temperaturas ya redondeadas: el dibujo solo se rehace cuando cambia alguna.
private struct Temps: Equatable {
    private var values: [SensorGroup.Part: Double] = [:]

    init(_ groups: [SensorGroup]) {
        for group in groups { values[group.part] = group.average.rounded() }
    }

    subscript(piece: Piece) -> Double? { piece.part.flatMap { values[$0] } }

    func level(_ piece: Piece) -> Level {
        guard let part = piece.part, let temp = values[part] else { return .normal }
        return part.level(temp)
    }
}

private func hex(_ value: Int, _ opacity: Double = 1) -> Color {
    Color(red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255).opacity(opacity)
}

private let pipes: (wide: Path, thin: Path) = (
    Path { $0.move(to: CGPoint(x: 330, y: 112))
        $0.addCurve(to: CGPoint(x: 276, y: 50), control1: CGPoint(x: 304, y: 108), control2: CGPoint(x: 312, y: 50))
        $0.addLine(to: CGPoint(x: 164, y: 50)) },
    Path { $0.move(to: CGPoint(x: 330, y: 140))
        $0.addCurve(to: CGPoint(x: 272, y: 66), control1: CGPoint(x: 292, y: 138), control2: CGPoint(x: 310, y: 66))
        $0.addLine(to: CGPoint(x: 170, y: 66)) })

/// Todo lo que no se mueve, salvo las cifras.
private struct MacDrawing: View, Equatable {
    var temps: Temps
    var dark: Bool

    /// Cada color tiene su versión oscura y su versión clara.
    private func tone(_ night: Int, _ day: Int) -> Color { hex(dark ? night : day) }

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / Piece.plane.width, y: size.height / Piece.plane.height)
            context.translateBy(x: 0, y: Piece.top)
            chassis(&context)
            board(&context)
            heat(&context)
            cooling(&context)
            pieces(&context)
        }
    }

    private func box(_ context: inout GraphicsContext, _ rect: CGRect, _ radius: CGFloat,
                     _ fill: GraphicsContext.Shading, stroke: Color? = nil, width: CGFloat = 1) {
        let path = Path(roundedRect: rect, cornerRadius: radius)
        context.fill(path, with: fill)
        if let stroke { context.stroke(path, with: .color(stroke), lineWidth: width) }
    }

    private func box(_ context: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat,
                     _ fill: Color, stroke: Color? = nil, width: CGFloat = 1) {
        box(&context, CGRect(x: x, y: y, width: w, height: h), radius, .color(fill), stroke: stroke, width: width)
    }

    private func chassis(_ context: inout GraphicsContext) {
        var shell = context
        if !dark { shell.addFilter(.shadow(color: .black.opacity(0.18), radius: 4, x: 0, y: 2)) }
        box(&shell, CGRect(x: 6, y: 8, width: 748, height: 514), 34,
            .linearGradient(Gradient(colors: [tone(0x6D737E, 0xE6E8EC), tone(0x3A3F48, 0xC9CDD5)]), startPoint: CGPoint(x: 0, y: 8), endPoint: CGPoint(x: 0, y: 522)),
            stroke: dark ? nil : hex(0xB4BAC4))
        box(&context, 10, 12, 740, 506, 30, tone(0x0A0D13, 0xFAFAFC), stroke: dark ? nil : .white)
        box(&context, 130, 12, 500, 11, 5, tone(0x161B24, 0xD5D8DE))
        for x0 in [152.0, 468] { for k in 0..<16 { box(&context, x0 + Double(k) * 9, 14, 4, 7, 2, tone(0x03050A, 0x969DA9)) } }
        // Altavoces y trackpad, muy discretos.
        var dots = Path()
        for x0 in [34.0, 680] {
            for r in 0..<22 { for c in 0..<5 {
                dots.addEllipse(in: CGRect(x: x0 + Double(c * 11 + (r % 2) * 5) - 1.8, y: 248.2 + Double(r) * 11.5, width: 3.6, height: 3.6))
            } }
        }
        context.fill(dots, with: .color(tone(0x1D232E, 0xC8CDD6)))
        box(&context, CGRect(x: 252, y: 376, width: 256, height: 128), 12, .color(.clear), stroke: tone(0x232A36, 0xD6DAE1), width: 1.4)
    }

    private func board(_ context: inout GraphicsContext) {
        var path = Path()
        path.move(to: CGPoint(x: 128, y: 62))
        for p in [(300, 62), (300, 74), (734, 74)] { path.addLine(to: CGPoint(x: p.0, y: p.1)) }
        path.addQuadCurve(to: CGPoint(x: 744, y: 84), control: CGPoint(x: 744, y: 74))
        path.addLine(to: CGPoint(x: 744, y: 202))
        path.addQuadCurve(to: CGPoint(x: 734, y: 212), control: CGPoint(x: 744, y: 212))
        path.addLine(to: CGPoint(x: 312, y: 212))
        path.addQuadCurve(to: CGPoint(x: 292, y: 218), control: CGPoint(x: 300, y: 212))
        path.addCurve(to: CGPoint(x: 138, y: 218), control1: CGPoint(x: 260, y: 236), control2: CGPoint(x: 170, y: 236))
        path.addQuadCurve(to: CGPoint(x: 128, y: 200), control: CGPoint(x: 128, y: 210))
        path.closeSubpath()
        context.fill(path, with: .color(tone(0x0E1D1D, 0xEBEEF2)))
        context.stroke(path, with: .color(tone(0x1F3A37, 0xD5DAE1)), lineWidth: 1.2)
    }

    /// El resplandor del chip, del color de su temperatura.
    private func heat(_ context: inout GraphicsContext) {
        guard dark else { return }
        var layer = context
        layer.clip(to: Path(roundedRect: CGRect(x: 10, y: 12, width: 740, height: 506), cornerRadius: 30))
        func glow(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ temp: Double?, _ opacity: Double) {
            guard let temp else { return }
            let color = infrared(temp)
            var one = layer
            one.translateBy(x: x, y: y)
            one.scaleBy(x: 1, y: ry / rx)
            one.fill(Path(ellipseIn: CGRect(x: -rx, y: -rx, width: rx * 2, height: rx * 2)),
                     with: .radialGradient(Gradient(colors: [color.opacity(opacity), color.opacity(0)]),
                                           center: .zero, startRadius: 0, endRadius: rx))
        }
        glow(414, 144, 190, 130, temps[.cpu], 0.42)
        glow(226, 52, 110, 44, temps[.cpu].map { $0 - 8 }, 0.4)
    }

    private func cooling(_ context: inout GraphicsContext) {
        context.stroke(pipes.wide, with: .color(tone(0xB9774A, 0xC47546)), style: StrokeStyle(lineWidth: 11, lineCap: .round))
        context.stroke(pipes.thin, with: .color(tone(0xB9774A, 0xC47546)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        if !dark {
            // Un brillo por el centro del tubo, para que tenga volumen.
            context.stroke(pipes.wide, with: .color(hex(0xE8AD88)), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
            context.stroke(pipes.thin, with: .color(hex(0xE8AD88)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        for k in 0..<15 { box(&context, 160 + Double(k) * 8.4, 30, 4, 30, 1.5, tone(0x8D6148, 0xD4A283)) }
        let c = Piece.fanCenter
        for (radius, fill, stroke) in [(76.0, tone(0x141A24, 0xE8EAEE), tone(0x3B4452, 0xBFC5CE)), (65, tone(0x06080C, 0xD9DDE4), tone(0x06080C, 0xD9DDE4))] {
            box(&context, CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2), radius,
                .color(fill), stroke: stroke, width: 1.5)
        }
    }

    private func pieces(_ context: inout GraphicsContext) {
        // Puertos de carga.
        for y in [112.0, 148] {
            box(&context, 6, y, 13, 26, 4, tone(0x03050A, 0xFFFFFF), stroke: hex(0x8D95A2), width: 1.2)
            box(&context, 19, y + 10.5, 15, 5, 0, tone(0x2C3441, 0xAEB4BF))
        }
        // El chip: procesador, gráfica y memoria. De la memoria no hay sensor, así que queda en gris.
        box(&context, 310, 82, 244, 124, 14, tone(0x1B212B, 0xF3F4F6), stroke: tone(0xB39662, 0xB89A62), width: 1.4)
        box(&context, 528, 92, 18, 104, 5, tone(0x11151D, 0xE1E4E9), stroke: tone(0x3A4250, 0xC8CDD6))
        var turned = context
        turned.translateBy(x: 537, y: 144)
        turned.rotate(by: .degrees(-90))
        turned.draw(Text("RAM").font(.system(size: 11, weight: .semibold)).foregroundStyle(tone(0x8791A2, 0x525B69)), at: .zero)

        for piece in [Piece.cpu, .gpu, .charger, .ssd, .wifi] {
            surface(&context, piece.rect, piece.radius, temps[piece], temps.level(piece))
        }
        // La batería, igual que las demás: sus cinco celdas van del color de su temperatura.
        for cell in Piece.cells {
            surface(&context, cell, 12, temps[.battery], temps.level(.battery), battery: true)
        }
    }

    private func surface(_ context: inout GraphicsContext, _ rect: CGRect, _ radius: CGFloat, _ temp: Double?, _ level: Level, battery: Bool = false) {
        var base = context
        if !dark { base.addFilter(.shadow(color: .black.opacity(0.14), radius: 3, x: 0, y: 2)) }
        box(&base, rect, radius, .color(tone(0x0D1118, 0xFFFFFF)))
        guard let temp else {
            box(&context, rect, radius, .color(.clear), stroke: tone(0x3A4250, 0xBBC0CA), width: 1.4)
            return
        }
        let color = infrared(temp, light: !dark, battery: battery)
        let tint = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [color.opacity(dark ? 0.42 : 0.3), color.opacity(dark ? 0.14 : 0.12)]),
            startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY))
        if dark {
            box(&context, rect, radius, tint, stroke: color, width: 1.6)
            return
        }
        // En claro el color va además en una franja llena; el borde fuerte, solo si está templada o caliente.
        box(&context, rect, radius, tint)
        var strip = context
        strip.clip(to: Path(roundedRect: rect, cornerRadius: radius))
        strip.fill(Path(CGRect(x: rect.minX, y: rect.maxY - 7, width: rect.width, height: 7)), with: .color(color))
        box(&context, rect, radius, .color(.clear),
            stroke: level == .normal ? color.opacity(0.45) : level.tint(light: true), width: level == .normal ? 1.2 : 2.2)
    }
}

// MARK: - Vista

struct ScannerView: View {
    /// En el popover de la barra de menús las piezas son pequeñas: nombres cortos.
    var compact = false
    /// La pieza con el desplegable abierto. La guarda quien contiene la vista, para que Escape lo cierre antes que ella.
    @Binding var selected: Piece?
    @Environment(Monitor.self) private var monitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var groups: [SensorGroup] = []
    @State private var popoverHeight: CGFloat = 0
    @State private var drawingHeight: CGFloat = 0

    var body: some View {
        let fan = monitor.snapshot?.fan
        let temps = Temps(groups)
        VStack(alignment: .leading, spacing: 12) {
            status(temps)
            scanner(temps, fan).zIndex(1)
            legend
            Text("Pulsa una pieza para ver más. La forma y la posición son orientativas.")
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
        // Lo que el desplegable asome por abajo, se puede alcanzar desplazando.
        .padding(.bottom, overflow)
        .task {
            while !Task.isCancelled {
                let new = monitor.parts()
                if new != groups { groups = new }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// La escala con marcas intermedias, para poder leer a qué temperatura corresponde cada color.
    private var legend: some View {
        let light = colorScheme == .light
        let stops = (light ? lightPalette : palette).map {
            Gradient.Stop(color: infrared($0.t, light: light), location: ($0.t - 34) / 61)
        }
        return VStack(spacing: 4) {
            LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
                .frame(height: 8).clipShape(.capsule)
            GeometryReader { geo in
                ForEach([34.0, 50, 65, 80, 95], id: \.self) { t in
                    Text(t.degrees)
                        .fixedSize()
                        .position(x: min(geo.size.width - 10, max(10, geo.size.width * (t - 34) / 61)), y: geo.size.height / 2)
                }
            }
            .frame(height: 14)
            Text("La batería aguanta menos: naranja desde 35°, rojo desde 40°.")
        }
        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Escala de color, de azul a 34 grados a rojo a 95. La batería se pone naranja desde 35 grados")
    }

    private var overflow: CGFloat {
        guard let selected else { return 0 }
        let top = (selected.rect.maxY + Piece.top) / Piece.plane.height * drawingHeight + 10
        return max(0, top + popoverHeight - drawingHeight - 40)
    }

    private func group(_ part: SensorGroup.Part?) -> SensorGroup? { groups.first { $0.part == part } }

    /// Una frase con lo que pasa, antes de mirar el dibujo.
    private func status(_ temps: Temps) -> some View {
        let notable = Piece.allCases.filter { temps.level($0) > .normal }
        let hot = notable.filter { temps.level($0) == .hot }
        let warm = notable.filter { temps.level($0) == .warm }
        func list(_ pieces: [Piece]) -> String {
            pieces.enumerated().map { $0.offset == 0 || $0.element == .ssd ? $0.element.title : $0.element.title.lowercased(with: nil) }
                .formatted(.list(type: .and).locale(Locale(identifier: "es_ES")))
        }
        let level = hot.first.map { _ in Level.hot } ?? warm.first.map { _ in Level.warm } ?? .normal
        let title: String
        let detail: String
        if groups.isEmpty {
            title = "Leyendo sensores…"
            detail = " "
        } else if !hot.isEmpty {
            title = hot.count == 1 ? "\(hot[0].title): \(Level.hot.word(feminine: false).lowercased())" : "\(hot.count) piezas calientes"
            detail = hot.count > 1 ? "\(list(hot))." : warm.isEmpty ? "El resto, con normalidad." : "Además: \(list(warm))."
        } else if !warm.isEmpty {
            title = warm.count == 1 ? "\(warm[0].title): \(Level.warm.word(feminine: warm[0].feminine).lowercased())" : "\(warm.count) piezas templadas"
            detail = warm.count > 1 ? "\(list(warm))." : "El resto, con normalidad."
        } else {
            title = "Todo normal"
            detail = "Ninguna pieza está templada."
        }
        return HStack(spacing: 10) {
            Circle().fill(groups.isEmpty ? Color.secondary : level.color).frame(width: 10, height: 10).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            Text(monitor.control.active ? "Manda Brisa" : "Manda macOS")
                .font(.caption).foregroundStyle(.secondary).fixedSize()
                .padding(.horizontal, 10).padding(.vertical, 4)
                .overlay(Capsule().strokeBorder(.quaternary))
        }
        .contentTransition(.opacity)
        .animation(Motion.change, value: title)
    }

    private func scanner(_ temps: Temps, _ fan: FanReading?) -> some View {
        let rpm = fan.map { $0.rpm < 100 ? 0 : $0.rpm } ?? 0
        return GeometryReader { geo in
            let k = geo.size.width / Piece.plane.width
            let frame = { (rect: CGRect) in CGRect(x: rect.minX * k, y: (rect.minY + Piece.top) * k, width: rect.width * k, height: rect.height * k) }
            ZStack(alignment: .topLeading) {
                MacDrawing(temps: temps, dark: colorScheme == .dark).equatable()
                    .accessibilityHidden(true)
                // Lo que se mueve lo anima Core Animation: la app no gasta CPU por fotograma.
                MotionLayers(rpm: rpm, hot: NSColor(infrared(max(66, ((temps[.cpu] ?? 40) / 4).rounded() * 4), light: colorScheme == .light)), still: reduceMotion, dark: colorScheme == .dark)
                    .accessibilityHidden(true)
                readings(temps, fan, k: k, frame: frame).allowsHitTesting(false).accessibilityHidden(true)
                // Con un desplegable abierto, el resto se oscurece; pulsar fuera lo cierra.
                Dim(area: frame(CGRect(x: 6, y: 8, width: 748, height: 514)), areaRadius: 34 * k,
                    holes: selected?.areas.map(frame) ?? [], radius: (selected?.radius ?? 0) * k)
                    .fill((colorScheme == .dark ? Color.black.opacity(0.55) : Color.white.opacity(0.62)).opacity(selected == nil ? 0 : 1), style: FillStyle(eoFill: true))
                    .contentShape(.rect)
                    .onTapGesture { select(nil) }
                    .allowsHitTesting(selected != nil)
                    .accessibilityHidden(true)
                ForEach(Piece.allCases, id: \.self) { piece in
                    let areas = piece.areas.map(frame)
                    let r = areas.dropFirst().reduce(areas[0]) { $0.union($1) }
                    let shape = Areas(rects: areas.map { $0.offsetBy(dx: -r.minX, dy: -r.minY) }, radius: piece.radius * k)
                    Button { select(selected == piece ? nil : piece) } label: { Color.clear }
                        .buttonStyle(PieceStyle(shape: shape, selected: selected == piece))
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                        .accessibilityLabel("\(piece.title) \(value(piece, temps, fan))")
                        .accessibilityHint("Muestra más información")
                }
                if let selected {
                    popover(selected, temps, fan, around: frame(selected.rect), width: geo.size.width)
                        .id(selected)
                }
            }
        }
        .aspectRatio(Piece.plane.width / Piece.plane.height, contentMode: .fit)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { drawingHeight = $0 }
    }

    private func select(_ piece: Piece?) {
        withAnimation(reduceMotion ? Motion.change : Motion.pop) { selected = piece }
    }

    /// La cifra y el nombre dentro de cada pieza, y un punto en las que están templadas o calientes.
    private func readings(_ temps: Temps, _ fan: FanReading?, k: CGFloat, frame: @escaping (CGRect) -> CGRect) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Piece.allCases, id: \.self) { piece in
                let r = frame(piece.rect)
                if piece == .fan {
                    VStack(spacing: -1) {
                        Text(fan.map { $0.rpm.rpmText } ?? "—").font(.system(size: max(9, 17 * k), weight: .bold)).monospacedDigit()
                        Text("rpm").font(.system(size: max(7, 11 * k))).foregroundStyle(colorScheme == .dark ? .white.opacity(0.62) : hex(0x48484A))
                    }
                    .position(x: r.midX, y: r.midY)
                } else {
                    let big: CGFloat = piece == .cpu || piece == .gpu ? 34 : 29
                    VStack(spacing: 1) {
                        Text(temps[piece]?.degrees ?? "—")
                            .font(.system(size: max(11, big * k), weight: .bold)).monospacedDigit()
                        Text(compact ? piece.shortTitle : piece.title)
                            .font(.system(size: max(9.5, 14 * k), weight: .medium)).foregroundStyle(colorScheme == .dark ? .white.opacity(0.8) : hex(0x48484A))
                    }
                    .fixedSize()
                    .position(x: r.midX, y: r.midY)
                    if temps.level(piece) > .normal {
                        Circle().fill(temps.level(piece).tint(light: colorScheme == .light))
                            .overlay(Circle().strokeBorder(colorScheme == .dark ? hex(0x0A0D13) : .white, lineWidth: 2))
                            .frame(width: max(9, 16 * k), height: max(9, 16 * k))
                            .position(x: r.maxX, y: r.minY)
                    }
                }
            }
        }
        .foregroundStyle(colorScheme == .dark ? .white : hex(0x1D1D1F))
    }

    private func value(_ piece: Piece, _ temps: Temps, _ fan: FanReading?) -> String {
        if piece == .fan { return fan.map { "\($0.rpm.rpmText) rpm" } ?? "—" }
        guard let temp = temps[piece] else { return "sin dato" }
        return "\(temp.degrees), \(temps.level(piece).word(feminine: piece.feminine).lowercased())"
    }

    private func popover(_ piece: Piece, _ temps: Temps, _ fan: FanReading?, around r: CGRect, width: CGFloat) -> some View {
        let w = min(272, width)
        let x = min(max(0, r.midX - w / 2), width - w)
        let arrow = min(max(18, r.midX - x), w - 18)
        let card = PiecePopover(piece: piece, group: group(piece.part), fan: piece == .fan ? fan : nil,
                                brisa: monitor.control.active, arrowX: arrow) { select(nil) }
            .frame(width: w)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { popoverHeight = $0 }
        let anchor = UnitPoint(x: arrow / w, y: 0)
        return card.offset(x: x, y: r.maxY + 4)
        .transition(reduceMotion ? .opacity
                    : .asymmetric(insertion: .scale(scale: 0.86, anchor: anchor).combined(with: .opacity), removal: .opacity))
    }
}

/// La carcasa menos el hueco de la pieza elegida.
private struct Dim: Shape {
    var area: CGRect
    var areaRadius: CGFloat
    var holes: [CGRect]
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: area, cornerRadius: areaRadius)
        for hole in holes { path.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius)) }
        return path
    }
}

/// La silueta de una pieza: uno o varios recuadros redondeados.
private struct Areas: Shape {
    var rects: [CGRect]
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for r in rects { path.addRoundedRect(in: r, cornerSize: CGSize(width: radius, height: radius)) }
        return path
    }
}

/// La pieza se ilumina al pasar el ratón, se hunde al pulsarla y, elegida, se rodea de blanco.
private struct PieceStyle: ButtonStyle {
    var shape: Areas
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        PieceBody(configuration: configuration, style: self)
    }

    private struct PieceBody: View {
        let configuration: Configuration
        let style: PieceStyle
        @State private var hovering = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.colorScheme) private var colorScheme

        var body: some View {
            let shape = style.shape
            configuration.label
                .background(Color.primary.opacity(configuration.isPressed ? 0.16 : hovering ? 0.08 : 0), in: shape)
                .overlay(shape.stroke((colorScheme == .dark ? Color.white : Color.accentColor).opacity(style.selected ? 1 : 0), lineWidth: 2.5))
                .contentShape(shape)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
                .animation(Motion.press, value: configuration.isPressed)
                .animation(Motion.press, value: hovering)
                .onHover { hovering = $0 }
        }
    }
}

// MARK: - Desplegable

/// Recuadro redondeado con la flecha arriba, en una sola silueta para que el cristal sea de una pieza.
private struct Bubble: Shape {
    var arrowX: CGFloat
    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY + 7, width: rect.width, height: rect.height - 7)
        let arrow = Path {
            $0.move(to: CGPoint(x: arrowX - 9, y: body.minY + 1))
            $0.addLine(to: CGPoint(x: arrowX, y: rect.minY))
            $0.addLine(to: CGPoint(x: arrowX + 9, y: body.minY + 1))
            $0.closeSubpath()
        }
        return Path(roundedRect: body, cornerRadius: 18).union(arrow)
    }
}

private struct PiecePopover: View {
    var piece: Piece
    var group: SensorGroup?
    var fan: FanReading?
    var brisa: Bool
    var arrowX: CGFloat
    var close: () -> Void
    /// Pasa a true al aparecer: de ahí salen las entradas. Las lecturas que cambian después no se animan.
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var light: Bool { colorScheme == .light }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if let fan {
                fanRows(fan)
            } else if let part = piece.part, let group {
                zones(part, group.average).modifier(rise(0))
                sensors(part, group).modifier(rise(1))
            } else {
                Text("Este Mac no da la temperatura de esta pieza.").modifier(rise(0))
            }
            explanation.modifier(rise(3))
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 7)
        .glassEffect(.regular.tint(light ? .white.opacity(0.55) : hex(0x212126, 0.6)), in: Bubble(arrowX: arrowX))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(piece.title)
        .onAppear { shown = true }
    }

    /// Cada bloque entra un poco después que el anterior.
    private func rise(_ order: Int) -> Rise {
        Rise(shown: shown, delay: 0.06 + 0.05 * Double(order), still: reduceMotion)
    }

    private func grow(_ delay: Double) -> Animation? {
        reduceMotion ? nil : .smooth(duration: 0.32).delay(delay)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(piece.title).font(.headline).foregroundStyle(.primary)
            Spacer()
            if let fan {
                badge(.cyan, fan.word.prefix(1).uppercased() + fan.word.dropFirst())
            } else if let part = piece.part, let group {
                let level = part.level(group.average)
                // La etiqueta va con la media; si algún sensor ya se sale, que no parezca que se contradicen.
                let mixed = level == .normal && part.level(group.hottest) > .normal
                badge(level.tint(light: light), level.word(feminine: piece.feminine) + (mixed ? " de media" : ""))
            }
            Button(action: close) { Image(systemName: "xmark").font(.caption.bold()).frame(width: 22, height: 22) }
                .buttonStyle(.plain)
                .background(Color.primary.opacity(0.1), in: .circle)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Cerrar")
        }
    }

    private func badge(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(text).foregroundStyle(.primary)
        }
    }

    /// Dónde cae la temperatura entre normal, templada y caliente.
    private func zones(_ part: SensorGroup.Part, _ temp: Double) -> some View {
        let fraction = { (t: Double) in
            CGFloat(min(1, max(0, (t - part.range.lowerBound) / (part.range.upperBound - part.range.lowerBound))))
        }
        let (warm, hot) = (fraction(part.limits.warm), fraction(part.limits.hot))
        return GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .topLeading) {
                Capsule().fill(Level.normal.color.opacity(0.45)).frame(width: w * warm - 1, height: 6)
                Capsule().fill(Level.warm.color.opacity(0.5)).frame(width: w * (hot - warm) - 2, height: 6).offset(x: w * warm + 1)
                Capsule().fill(Level.hot.color.opacity(0.5)).frame(width: w * (1 - hot) - 1, height: 6).offset(x: w * hot + 1)
                Capsule().fill(Color.primary).frame(width: 4, height: 12)
                    .offset(x: (shown || reduceMotion ? fraction(temp) * w : 0) - 2, y: -3)
                    .animation(grow(0.06), value: shown)
                Text(part.limits.warm.degrees).position(x: w * warm, y: 16)
                Text(part.limits.hot.degrees).position(x: w * hot, y: 16)
            }
        }
        .font(.caption2)
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel("Templada desde \(part.limits.warm.degrees), caliente desde \(part.limits.hot.degrees)")
    }

    /// Una barra por sensor. Con muchos, las cifras no caben y quedan en la ayuda de cada una.
    private func sensors(_ part: SensorGroup.Part, _ group: SensorGroup) -> some View {
        let count = group.sensors.count
        let labels = count <= 10
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(count == 1 ? "1 sensor" : "\(count) sensores")
                Spacer()
                if count > 1 {
                    Text("\(labels ? "" : "mínimo \(group.sensors.map(\.temp).min()?.degrees ?? "—") · ")máximo \(group.hottest.degrees)")
                }
            }
            .monospacedDigit()
            if count > 1 {
                HStack(alignment: .bottom, spacing: labels ? 4 : 1) {
                    ForEach(Array(group.sensors.enumerated()), id: \.element.id) { i, sensor in
                        let height = max(6, min(1, (sensor.temp - part.range.lowerBound) / (part.range.upperBound - part.range.lowerBound)) * 44)
                        VStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: labels ? 3 : 1.5)
                                .fill(infrared(sensor.temp, light: light, battery: piece == .battery))
                                .frame(maxWidth: 22)
                                .frame(height: height)
                                .scaleEffect(y: shown || reduceMotion ? 1 : 0, anchor: .bottom)
                                .animation(grow(0.08 + 0.14 * Double(i) / Double(count)), value: shown)
                            if labels {
                                Text("\(Int(sensor.temp.rounded()))").font(.caption2).monospacedDigit()
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .help("\(sensor.id): \(sensor.temp.degrees)")
                    }
                }
                .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func fanRows(_ fan: FanReading) -> some View {
        let fraction = min(1, max(0, (fan.rpm - fan.minRPM) / (fan.maxRPM - fan.minRPM)))
        row("Velocidad", "\(fan.rpm.rpmText) rpm").modifier(rise(0))
        VStack(spacing: 4) {
            GeometryReader { geo in
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(.cyan)
                    .frame(width: shown || reduceMotion ? max(0, geo.size.width * fraction) : 0)
                    .animation(grow(0.12), value: shown)
            }
            .frame(height: 6)
            HStack {
                Text("mín. \(fan.minRPM.rpmText)")
                Spacer()
                Text("máx. \(fan.maxRPM.rpmText)")
            }
            .font(.caption2).monospacedDigit()
        }
        .modifier(rise(1))
        row("Quién manda", brisa ? "Brisa" : "macOS").modifier(rise(2))
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).bold().monospacedDigit().foregroundStyle(.primary)
        }
        .accessibilityElement(children: .combine)
    }

    private var explanation: some View {
        let advice: String? = piece.part.flatMap { part in
            group.map { part.level($0.average) == .normal ? "No hace falta hacer nada." : piece.advice }
        }
        let extra = Text(advice.map { " \($0)" } ?? "").foregroundStyle(.primary)
        return Text("\(Text(piece.about))\(extra)")
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Rise: ViewModifier {
    var shown: Bool
    var delay: Double
    var still: Bool
    func body(content: Content) -> some View {
        content
            .opacity(shown || still ? 1 : 0)
            .offset(y: shown || still ? 0 : 5)
            .animation(still ? nil : .smooth(duration: 0.28).delay(delay), value: shown)
    }
}

// MARK: - Movimiento

private struct MotionLayers: NSViewRepresentable {
    var rpm: Double
    var hot: NSColor
    var still: Bool
    var dark: Bool
    func makeNSView(context: NSViewRepresentableContext<MotionLayers>) -> MotionView { MotionView() }
    func updateNSView(_ view: MotionView, context: NSViewRepresentableContext<MotionLayers>) {
        view.update(rpm: rpm, hot: hot, still: still, dark: dark)
    }
}

/// Aspas y aire, en coordenadas del plano.
private final class MotionView: NSView {
    private let root = CALayer()
    private var state = (rpm: -1.0, hot: NSColor.clear, still: false, dark: true)

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        root.anchorPoint = .zero
        root.bounds = CGRect(origin: .zero, size: Piece.plane)
        layer?.addSublayer(root)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.position = .zero
        root.setAffineTransform(CGAffineTransform(scaleX: bounds.width / Piece.plane.width, y: bounds.height / Piece.plane.height))
        CATransaction.commit()
    }

    func update(rpm: Double, hot: NSColor, still: Bool, dark: Bool) {
        // Rehacer las animaciones da un salto: solo con cambios que se noten.
        guard state.rpm < 0 || abs(rpm - state.rpm) > max(250, state.rpm * 0.08) || (rpm == 0) != (state.rpm == 0)
                || hot != state.hot || still != state.still || dark != state.dark else { return }
        state = (rpm, hot, still, dark)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        addRotor(rpm: still ? 0 : rpm)
        if rpm > 0, !still {
            addAir(rpm: rpm, hot: hot)
        }
        CATransaction.commit()
    }

    private func addRotor(rpm: Double) {
        let c = Piece.fanCenter
        let rotor = CAShapeLayer()
        rotor.position = CGPoint(x: c.x, y: c.y + Piece.top)
        let blades = CGMutablePath()
        for i in 0..<29 {
            let turn = CGAffineTransform(rotationAngle: Double(i) * 2 * .pi / 29)
            blades.move(to: CGPoint(x: 0, y: -27), transform: turn)
            blades.addQuadCurve(to: CGPoint(x: 13, y: -61), control: CGPoint(x: 17, y: -43), transform: turn)
        }
        rotor.path = blades
        rotor.strokeColor = NSColor(hex(state.dark ? 0x8A94A6 : 0x626B79)).cgColor
        rotor.fillColor = nil
        rotor.lineWidth = 3
        rotor.lineCap = .round
        root.addSublayer(rotor)
        // El eje, quieto, encima de las aspas: ahí van las rpm.
        let hub = CAShapeLayer()
        hub.path = CGPath(ellipseIn: CGRect(x: c.x - 27, y: c.y + Piece.top - 27, width: 54, height: 54), transform: nil)
        hub.fillColor = NSColor(hex(state.dark ? 0x1D2430 : 0xFFFFFF)).cgColor
        hub.strokeColor = NSColor(hex(state.dark ? 0x485263 : 0xB8BFC9)).cgColor
        root.addSublayer(hub)
        guard rpm > 0 else { return }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.byValue = 2 * Double.pi
        spin.duration = 7000 / rpm * 1.6   // mucho más lento que el real, o sería un borrón
        spin.repeatCount = .infinity
        rotor.add(spin, forKey: "spin")
    }

    private func dashed(_ path: CGPath, _ color: NSColor, width: CGFloat, dash: [NSNumber], speed: Double) {
        var shift = CGAffineTransform(translationX: 0, y: Piece.top)
        let line = CAShapeLayer()
        line.path = path.copy(using: &shift)
        line.strokeColor = color.cgColor
        line.fillColor = nil
        line.lineWidth = width
        line.lineCap = .round
        line.lineDashPattern = dash
        let period = dash.reduce(0) { $0 + $1.doubleValue }
        let flow = CABasicAnimation(keyPath: "lineDashPhase")
        flow.byValue = -period
        flow.duration = period / speed
        flow.repeatCount = .infinity
        line.add(flow, forKey: "flow")
        root.addSublayer(line)
    }

    private func addAir(rpm: Double, hot: NSColor) {
        let cold = NSColor(hex(state.dark ? 0x6BC7FF : 0x0A72C9))
        func path(_ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double), _ d: (Double, Double)) -> CGPath {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: a.0, y: a.1))
            p.addCurve(to: CGPoint(x: d.0, y: d.1), control1: CGPoint(x: b.0, y: b.1), control2: CGPoint(x: c.0, y: c.1))
            return p
        }
        let speed = 30 + 90 * min(1, rpm / 7000)   // puntos del plano por segundo
        // Entra frío por el lado hacia el ventilador.
        for track in [path((14, 62), (60, 52), (112, 74), (148, 104)), path((14, 236), (70, 240), (120, 220), (160, 196))] {
            dashed(track, cold, width: 3.5, dash: [2, 13], speed: speed)
        }
        // Sale caliente por encima de la bisagra.
        for (x0, x1) in [(178.0, 162.0), (208, 202), (238, 242), (268, 282)] {
            dashed(path((x0, 28), (x0, 6), (x1, -8), (x1, -34)), hot, width: 3.5, dash: [2, 13], speed: speed)
        }
        // El calor viaja por los tubos, del chip a las aletas.
        let pulse = NSColor(hex(state.dark ? 0xFFD9A1 : 0xFFFFFF, 0.85))
        dashed(pipes.wide.cgPath, pulse, width: 3.3, dash: [14, 34], speed: speed)
        dashed(pipes.thin.cgPath, pulse, width: 1.8, dash: [14, 34], speed: speed)
    }
}
