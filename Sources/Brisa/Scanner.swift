import BrisaCore
import SwiftUI

/// Piezas del esquema, en un plano de 760 × 400 (el Mac visto desde arriba, sin teclado).
private enum Piece: CaseIterable {
    case fan, chip, ssd, wifi, charger, battery

    static let plane = CGSize(width: 760, height: 400)
    static let fanCenter = CGPoint(x: 215, y: 126)
    // Dónde nace el calor de cada pieza, dentro de su recuadro.
    static let die = CGRect(x: 370, y: 89, width: 52, height: 74)
    static let ram = [CGRect(x: 424, y: 89, width: 22, height: 34), CGRect(x: 424, y: 129, width: 22, height: 34)]
    static let nand = [CGRect(x: 498, y: 101, width: 32, height: 50), CGRect(x: 536, y: 101, width: 32, height: 50)]
    static let cells = [40.0, 178, 316, 454, 592].map { CGRect(x: $0, y: 250, width: 128, height: 104) }

    /// Recuadro de la pieza: se dibuja, se toca y lleva la cifra en el centro.
    var rect: CGRect {
        switch self {
        case .fan: CGRect(x: 147, y: 58, width: 136, height: 136)
        case .charger: CGRect(x: 36, y: 86, width: 82, height: 80)
        case .chip: CGRect(x: 342, y: 86, width: 108, height: 80)
        case .ssd: CGRect(x: 486, y: 86, width: 94, height: 80)
        case .wifi: CGRect(x: 596, y: 86, width: 88, height: 80)
        case .battery: CGRect(x: 36, y: 246, width: 688, height: 112)
        }
    }
    /// Los nombres van alineados bajo las piezas; el de la batería, dentro de ella.
    var namePoint: CGPoint { CGPoint(x: rect.midX, y: self == .battery ? 328 : 214) }
    var valuePoint: CGPoint { CGPoint(x: rect.midX, y: self == .battery ? 293 : rect.midY) }
    var title: String {
        switch self {
        case .fan: "Ventilador"
        case .chip: "Chip M"
        case .ssd: "SSD"
        case .wifi: "Wi-Fi"
        case .charger: "Cargador"
        case .battery: "Batería"
        }
    }
    var part: SensorGroup.Part? {
        switch self {
        case .fan: nil
        case .chip: .cpu
        case .ssd: .ssd
        case .wifi: .wifi
        case .charger: .charger
        case .battery: .battery
        }
    }
    var about: String {
        switch self {
        case .fan: "Saca el calor del chip: mete aire por los lados y lo expulsa junto a la bisagra."
        case .chip: "Procesador, gráfica y memoria en la misma pieza. Es lo que más calienta."
        case .ssd: "Donde se guarda todo. Sube al copiar o instalar cosas grandes."
        case .wifi: "Red y Bluetooth. Sube algo con descargas largas."
        case .charger: "Circuito de carga, junto a los puertos. Sube mientras carga."
        case .battery: "Sufre con el calor: mejor por debajo de 35°."
        }
    }
}

// MARK: - Color y mapa de calor

/// De azul frío a rojo sobre azul noche, de 28° a 95°.
private let palette: [(t: Double, r: Double, g: Double, b: Double)] = [
    (28, 5, 16, 28), (34, 31, 95, 208), (47, 53, 198, 232), (62, 255, 214, 10), (76, 255, 106, 0), (95, 255, 45, 32),
]

private func rgb(_ temp: Double) -> (Double, Double, Double) {
    let t = min(95, max(28, temp))
    let i = max(1, palette.firstIndex { $0.t >= t } ?? palette.count - 1)
    let (a, b) = (palette[i - 1], palette[i])
    let k = (t - a.t) / (b.t - a.t)
    return (a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k)
}

private func infrared(_ temp: Double) -> Color {
    let c = rgb(temp)
    return Color(red: c.0 / 255, green: c.1 / 255, blue: c.2 / 255)
}

private struct Source: Equatable {
    var rect: CGRect
    var temp: Double
    var spread: Double
}

/// Calor continuo: cada pieza irradia alrededor y donde se juntan se mezclan.
private func thermalImage(_ sources: [Source]) -> CGImage? {
    let width = 190, height = 100, base = 28.0
    var pixels = [UInt8](repeating: 255, count: width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let px = (Double(x) + 0.5) * 4, py = (Double(y) + 0.5) * 4
            var sum = 0.0, heat = 0.0, strongest = 0.0
            for s in sources {
                let dx = max(s.rect.minX - px, 0, px - s.rect.maxX), dy = max(s.rect.minY - py, 0, py - s.rect.maxY)
                let w = exp(-(dx * dx + dy * dy) / (s.spread * s.spread))
                sum += w * w
                heat += w * w * (s.temp - base)
                strongest = max(strongest, w)
            }
            let c = rgb(base + (sum > 0 ? heat / sum * strongest : 0))
            let i = (y * width + x) * 4
            pixels[i] = UInt8(c.0); pixels[i + 1] = UInt8(c.1); pixels[i + 2] = UInt8(c.2)
        }
    }
    guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                   space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                   provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
}

private func sources(_ groups: [SensorGroup]) -> [Source] {
    func group(_ part: SensorGroup.Part) -> SensorGroup? { groups.first { $0.part == part } }
    var all: [Source] = []
    if let cpu = group(.cpu) {
        // Un punto por sensor, repartidos por el chip (el reparto es ilustrativo).
        let columns = 5, rows = max(1, (cpu.sensors.count + columns - 1) / columns)
        let w = Piece.die.width / Double(columns), h = Piece.die.height / Double(rows)
        for (i, sensor) in cpu.sensors.enumerated() {
            let rect = CGRect(x: Piece.die.minX + Double(i % columns) * w, y: Piece.die.minY + Double(i / columns) * h, width: w, height: h)
            all.append(Source(rect: rect, temp: sensor.temp, spread: 36))
        }
        // El tubo de calor lleva parte del calor hasta el disipador.
        let hot = cpu.average
        for (i, p) in [CGPoint(x: 344, y: 120), CGPoint(x: 322, y: 74), CGPoint(x: 292, y: 50)].enumerated() {
            all.append(Source(rect: CGRect(origin: p, size: .zero), temp: hot - Double(i + 1) * 4, spread: 16))
        }
        all.append(Source(rect: CGRect(x: 170, y: 42, width: 118, height: 10), temp: hot - 16, spread: 18))
    }
    if let gpu = group(.gpu) { Piece.ram.forEach { all.append(Source(rect: $0, temp: gpu.average, spread: 36)) } }
    if let ssd = group(.ssd) { Piece.nand.forEach { all.append(Source(rect: $0, temp: ssd.average, spread: 44)) } }
    if let wifi = group(.wifi) { all.append(Source(rect: Piece.wifi.rect.insetBy(dx: 24, dy: 20), temp: wifi.average, spread: 46)) }
    if let charger = group(.charger) { all.append(Source(rect: CGRect(x: 57, y: 96, width: 40, height: 60), temp: charger.average, spread: 46)) }
    if let battery = group(.battery) { Piece.cells.forEach { all.append(Source(rect: $0.insetBy(dx: 12, dy: 12), temp: max(34, battery.average), spread: 42)) } }
    return all
}

// MARK: - Vista

struct ScannerView: View {
    /// En el popover no caben los nombres sobre el dibujo.
    var compact = false
    @Environment(Monitor.self) private var monitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var groups: [SensorGroup] = []
    @State private var image: CGImage?
    @State private var selected = Piece.chip
    @State private var allSensors = false

    var body: some View {
        let fan = monitor.snapshot?.fan
        VStack(alignment: .leading, spacing: 10) {
            scanner(fan)
            HStack(spacing: 8) {
                Text("34°")
                LinearGradient(stops: palette.dropFirst().map { .init(color: infrared($0.t), location: ($0.t - 34) / 61) },
                               startPoint: .leading, endPoint: .trailing)
                    .frame(height: 6).clipShape(.capsule)
                Text("95°")
            }
            .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                figure("Giro", fan.map { "\($0.rpm.rpmText) rpm" } ?? "—")
                figure("Potencia", fan?.word ?? "—")
                figure("Manda", monitor.control.active ? "Brisa" : "macOS")
            }
            info(fan)
            Text("Toca una pieza. Temperaturas reales; la forma y la posición son orientativas.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .task {
            while !Task.isCancelled {
                let new = monitor.parts()
                if new != groups {
                    groups = new
                    image = thermalImage(sources(new))
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func group(_ part: SensorGroup.Part?) -> SensorGroup? { groups.first { $0.part == part } }

    private func figure(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.vertical, 8).padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func scanner(_ fan: FanReading?) -> some View {
        let rpm = fan.map { $0.rpm < 100 ? 0 : $0.rpm } ?? 0
        let chip = group(.cpu)?.average ?? 40
        return ZStack {
            infrared(28)
            if let image {
                Image(decorative: image, scale: 1).resizable().interpolation(.high)
            }
            Canvas { context, size in
                context.scaleBy(x: size.width / Piece.plane.width, y: size.height / Piece.plane.height)
                outlines(&context)
            }
            // Lo que se mueve lo anima Core Animation: la app no gasta CPU por fotograma.
            MotionLayers(rpm: rpm, hot: NSColor(infrared(max(66, (chip / 4).rounded() * 4))), still: reduceMotion)
                .accessibilityHidden(true)
            GeometryReader { geo in
                let k = geo.size.width / Piece.plane.width
                ForEach(Piece.allCases, id: \.self) { piece in
                    Button { selected = piece } label: { Color.clear.contentShape(.rect) }
                        .buttonStyle(.plain)
                        .frame(width: piece.rect.width * k, height: piece.rect.height * k)
                        .position(x: piece.rect.midX * k, y: piece.rect.midY * k)
                        .accessibilityLabel("\(piece.title) \(value(piece, fan))")
                    labels(piece, fan)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .aspectRatio(Piece.plane.width / Piece.plane.height, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 16))
        .environment(\.colorScheme, .dark)
    }

    private func value(_ piece: Piece, _ fan: FanReading?) -> String {
        if piece == .fan { return fan.map { "\($0.rpm.rpmText) rpm" } ?? "—" }
        return group(piece.part)?.average.degrees ?? "—"
    }

    /// Cifra grande sobre la pieza y nombre pequeño debajo, sin cajas ni guías.
    private func labels(_ piece: Piece, _ fan: FanReading?) -> some View {
        GeometryReader { geo in
            let k = geo.size.width / Piece.plane.width
            let on = piece == selected
            // Las rpm ya están en «Giro»: sobre el ventilador no se repiten.
            if piece != .fan {
                Text(value(piece, fan))
                    .font(.system(size: compact ? 14 : 23, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.55), radius: 2)
                    .position(x: piece.valuePoint.x * k, y: piece.valuePoint.y * k)
            }
            Text(piece.title)
                .font(.system(size: compact ? 9 : 11, weight: on ? .bold : .medium))
                .foregroundStyle(.white.opacity(on ? 1 : 0.7))
                .shadow(color: .black.opacity(0.6), radius: 2)
                .fixedSize()
                .position(x: piece.namePoint.x * k, y: piece.namePoint.y * k)
        }
    }

    private func outlines(_ context: inout GraphicsContext) {
        let ink = Color(red: 0.56, green: 0.85, blue: 1)
        func shape(_ rect: CGRect, _ radius: CGFloat, _ color: Color, fill: Color = .clear, width: CGFloat = 1.4) {
            let path = Path(roundedRect: rect, cornerRadius: radius)
            context.fill(path, with: .color(fill))
            context.stroke(path, with: .color(color), lineWidth: width)
        }

        // Carcasa y aletas del disipador.
        shape(CGRect(x: 14, y: 20, width: 732, height: 362), 28, ink.opacity(0.45), width: 2)
        for x in stride(from: 170.0, to: 292, by: 9) { shape(CGRect(x: x, y: 38, width: 5, height: 18), 1, ink.opacity(0.5)) }
        // Tubo de calor, del chip a las aletas.
        let pipe = Path {
            $0.move(to: CGPoint(x: 342, y: 126))
            $0.addCurve(to: CGPoint(x: 290, y: 48), control1: CGPoint(x: 316, y: 126), control2: CGPoint(x: 336, y: 48))
            $0.addLine(to: CGPoint(x: 172, y: 48))
        }
        let chip = group(.cpu)?.average ?? 40
        context.stroke(pipe, with: .color(infrared(chip).opacity(0.9)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        // Ventilador y recuadros de las piezas; la elegida, con borde blanco.
        for piece in Piece.allCases {
            let on = piece == selected
            let edge = on ? Color.white : (piece == .fan ? ink.opacity(0.7) : .white.opacity(0.22))
            shape(piece.rect, piece == .fan ? piece.rect.width / 2 : 18, edge,
                  fill: piece == .fan ? Color(red: 0.02, green: 0.06, blue: 0.11).opacity(0.7) : .black.opacity(0.22),
                  width: on ? 3 : 1.4)
        }
    }

    private func info(_ fan: FanReading?) -> some View {
        let group = group(selected.part)
        let gpu = selected == .chip ? self.group(.gpu) : nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(selected.title).font(.headline)
                Spacer()
                if let group {
                    Text("media \(group.average.degrees) · máximo \(group.hottest.degrees)")
                } else if selected == .fan, let fan {
                    Text("máximo \(fan.maxRPM.rpmText) rpm")
                }
            }
            .font(.callout).monospacedDigit()
            Text(selected.about).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if selected == .chip {
                DisclosureGroup("Ver sensor a sensor", isExpanded: $allSensors) {
                    VStack(alignment: .leading, spacing: 8) {
                        sensors("Procesador", group)
                        sensors("Gráfica", gpu)
                    }
                    .padding(.top, 6)
                }
                .font(.callout)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder private func sensors(_ title: String, _ group: SensorGroup?) -> some View {
        if let group {
            Text(title).font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 30), spacing: 4)], spacing: 4) {
                ForEach(group.sensors) { sensor in
                    Text("\(Int(sensor.temp.rounded()))")
                        .font(.caption2).bold().monospacedDigit()
                        .foregroundStyle((44..<84).contains(sensor.temp) ? .black : .white)
                        .frame(maxWidth: .infinity, minHeight: 20)
                        .background(infrared(sensor.temp), in: .rect(cornerRadius: 4))
                        .help(sensor.id)
                }
            }
        }
    }
}

// MARK: - Movimiento

private struct MotionLayers: NSViewRepresentable {
    var rpm: Double
    var hot: NSColor
    var still: Bool
    func makeNSView(context: NSViewRepresentableContext<MotionLayers>) -> MotionView { MotionView() }
    func updateNSView(_ view: MotionView, context: NSViewRepresentableContext<MotionLayers>) {
        view.update(rpm: rpm, hot: hot, still: still)
    }
}

/// Aspas y aire, en coordenadas del plano.
private final class MotionView: NSView {
    private let root = CALayer()
    private var state = (rpm: -1.0, hot: NSColor.clear, still: false)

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

    func update(rpm: Double, hot: NSColor, still: Bool) {
        // Rehacer las animaciones da un salto: solo con cambios que se noten.
        guard state.rpm < 0 || abs(rpm - state.rpm) > max(250, state.rpm * 0.08) || (rpm == 0) != (state.rpm == 0)
                || hot != state.hot || still != state.still else { return }
        state = (rpm, hot, still)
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
        let rotor = CAShapeLayer()
        rotor.position = Piece.fanCenter
        let blades = CGMutablePath()
        for i in 0..<9 {
            let turn = CGAffineTransform(rotationAngle: Double(i) * 2 * .pi / 9)
            blades.move(to: CGPoint(x: 0, y: -22), transform: turn)
            blades.addQuadCurve(to: CGPoint(x: 17, y: -60), control: CGPoint(x: 21, y: -36), transform: turn)
        }
        blades.addEllipse(in: CGRect(x: -19, y: -19, width: 38, height: 38))
        rotor.path = blades
        rotor.strokeColor = NSColor(red: 0.62, green: 0.89, blue: 1, alpha: 0.95).cgColor
        rotor.fillColor = nil
        rotor.lineWidth = 7
        rotor.lineCap = .round
        root.addSublayer(rotor)
        guard rpm > 0 else { return }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.byValue = 2 * Double.pi
        spin.duration = 7000 / rpm * 1.6   // mucho más lento que el real, o sería un borrón
        spin.repeatCount = .infinity
        rotor.add(spin, forKey: "spin")
    }

    private func addAir(rpm: Double, hot: NSColor) {
        let cold = NSColor(red: 0.35, green: 0.72, blue: 1, alpha: 1)
        func path(_ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double), _ d: (Double, Double)) -> CGPath {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: a.0, y: a.1))
            p.addCurve(to: CGPoint(x: d.0, y: d.1), control1: CGPoint(x: b.0, y: b.1), control2: CGPoint(x: c.0, y: c.1))
            return p
        }
        // Entra frío por el lado hacia el ventilador; sale caliente a través de las aletas.
        let intake = [
            path((12, 58), (72, 52), (130, 66), (166, 100)),
            path((12, 196), (70, 204), (132, 190), (168, 154)),
        ]
        let exhaust = [
            path((188, 66), (178, 46), (176, 30), (170, 4)),
            path((220, 60), (220, 42), (220, 22), (220, 4)),
            path((252, 70), (268, 50), (276, 30), (286, 4)),
        ]
        let speed = 30 + 90 * min(1, rpm / 7000)   // puntos del plano por segundo
        for (paths, color) in [(intake, cold), (exhaust, hot)] {
            for track in paths {
                let line = CAShapeLayer()
                line.path = track
                line.strokeColor = color.cgColor
                line.fillColor = nil
                line.lineWidth = 5
                line.lineCap = .round
                line.lineDashPattern = [3, 17]
                let flow = CABasicAnimation(keyPath: "lineDashPhase")
                flow.byValue = -20
                flow.duration = 20 / speed
                flow.repeatCount = .infinity
                line.add(flow, forKey: "air")
                root.addSublayer(line)
            }
        }
    }
}
