import Testing
@testable import BrisaCore

private let fanMin = 1199.0, fanMax = 7199.0

private func snap(_ avg: Double, hot: Double, gpu: Double? = nil) -> Snapshot {
    Snapshot(cpuAverage: avg, cpuHottest: hot, gpuHottest: gpu,
             fan: FanReading(rpm: fanMin, minRPM: fanMin, maxRPM: fanMax))
}

private func rpm(_ d: Decision) -> Double {
    if case .target(let v) = d.command { return v }
    return 0
}

private func run(_ c: inout Controller, _ s: Snapshot, _ seconds: ClosedRange<Int>,
                 _ context: Context = Context(), _ mode: Mode = .smart) -> Decision {
    var d = c.decide(s, context: context, mode: mode, at: Double(seconds.lowerBound))
    for t in seconds.dropFirst() { d = c.decide(s, context: context, mode: mode, at: Double(t)) }
    return d
}

@Test func laGraficaTambienProtege() {
    var c = Controller()
    let d = c.decide(snap(55, hot: 65, gpu: 101), context: Context(), mode: .quiet, at: 0)
    #expect(d.reason == .emergency && rpm(d) == fanMax)
}

@Test func elPuntoCalienteSubeElAireDeFormaProgresiva() {
    var a = Controller(), b = Controller()
    let warm = run(&a, snap(60, hot: 89), 0...30)
    let hotter = run(&b, snap(60, hot: 93), 0...30)
    #expect(warm.reason == .hotSpot && hotter.reason == .hotSpot)
    #expect(rpm(warm) < rpm(hotter) && rpm(hotter) < fanMax)
}

@Test func siElCalorNoBajaAnadeAirePocoAPocoYLuegoLoRetira() {
    var c = Controller()
    let early = run(&c, snap(84, hot: 85), 0...15)
    let late = run(&c, snap(84, hot: 85), 16...200)
    #expect(rpm(late) > rpm(early) && late.reason == .sustained)
    let cooled = run(&c, snap(45, hot: 55), 201...400)
    #expect(cooled.reason == .idle && cooled.command == .release)
}

@Test func antesDeFrenarEspera() {
    var c = Controller()
    let high = rpm(run(&c, snap(80, hot: 84), 0...30))
    #expect(rpm(run(&c, snap(45, hot: 55), 31...38)) >= high)
    #expect(rpm(run(&c, snap(45, hot: 55), 39...80)) < high)
}

@Test func siMacOSFrenaPorCalorVaFuerteAunqueHayaSilencio() {
    var c = Controller()
    let quiet = Context(inCall: true, isNight: true, pressure: .serious)
    let d = run(&c, snap(60, hot: 70), 0...30, quiet, .quiet)
    #expect(d.reason == .throttling && rpm(d) >= fanMin + 0.75 * (fanMax - fanMin) - 1)
}

@Test func bajoConsumoHaceMenosRuido() {
    var a = Controller(), b = Controller()
    let normal = run(&a, snap(70, hot: 75), 0...40)
    let low = run(&b, snap(70, hot: 75), 0...40, Context(lowPower: true))
    #expect(rpm(low) < rpm(normal) && low.reason == .saving)
}

@Test func unPicoDeCargaDeUnSegundoNoAcelera() {
    var c = Controller()
    let before = rpm(run(&c, snap(60, hot: 70), 0...30))
    let spike = c.decide(snap(60, hot: 70), context: Context(cpuLoad: 1), mode: .smart, at: 31)
    #expect(rpm(spike) == before)
}

@Test func elContextoNoDaSaltosAlCambiarElPuntoCaliente() {
    var values: [Double] = []
    for hot in [84.0, 85, 86] {
        var c = Controller()
        values.append(rpm(run(&c, snap(72, hot: hot), 0...60, Context(inCall: true))))
    }
    #expect(values[2] - values[0] < 800)
}

private let working = Context(cpuLoad: 0.8)

@Test func conPocaBateriaGastaMenosEnElVentilador() {
    var values: [Double] = []
    for context in [Context(), Context(onBattery: true, batteryLevel: 0.8),
                    Context(onBattery: true, batteryLevel: 0.35), Context(onBattery: true, batteryLevel: 0.1)] {
        var c = Controller()
        values.append(rpm(run(&c, snap(76, hot: 80), 0...60, context)))
    }
    #expect(values == values.sorted(by: >) && values[3] < values[0])
}

@Test func elAhorroNoMandaSobreElCalor() {
    var c = Controller()
    let d = run(&c, snap(80, hot: 94), 0...60, Context(onBattery: true, batteryLevel: 0.1))
    #expect(d.reason == .hotSpot && rpm(d) > fanMin + 0.6 * (fanMax - fanMin))
}

@Test func siMacOSAvisaConTrabajoExigenteEnfriaParaNoFrenar() {
    var a = Controller(), b = Controller()
    let light = run(&a, snap(65, hot: 75), 0...90, Context(cpuLoad: 0.2, pressure: .fair))
    let heavy = run(&b, snap(65, hot: 75), 0...90, Context(pressure: .fair, gpuLoad: 0.9))
    #expect(heavy.reason == .performance && rpm(heavy) > rpm(light))
}

@Test func enCalmaSueltaYAlVolverElTrabajoRecupera() {
    var c = Controller()
    #expect(run(&c, snap(45, hot: 55), 0...30).reason != .idle)
    #expect(run(&c, snap(45, hot: 55), 31...90).command == .release)
    #expect(run(&c, snap(70, hot: 82), 91...95, working).command != .release)
}

@Test func potenciaNiAhorraNiSuelta() {
    var c = Controller()
    let d = run(&c, snap(40, hot: 50), 0...120, Context(onBattery: true, batteryLevel: 0.1), .power)
    #expect(rpm(d) == fanMin)
}

@Test func unPicoDeUnSegundoNoDisparaElMaximo() {
    var c = Controller()
    _ = run(&c, snap(70, hot: 85), 0...20)
    #expect(c.decide(snap(70, hot: 96), context: Context(), mode: .smart, at: 21).reason != .emergency)
    #expect(run(&c, snap(70, hot: 96), 22...25).reason == .emergency)
}

@Test func elRuidoNoSeConfundeConUnaSubida() {
    let noise = [0.0, 3, -2, 1, -3, 2, 0, -1, 3, -2, 2]
    let flat = noise.enumerated().map { (time: Double($0.offset), temp: 70 + $0.element) }
    let ramp = noise.enumerated().map { (time: Double($0.offset), temp: 70 + Double($0.offset) + $0.element / 4) }
    #expect(Controller.certainRise(flat) == 0)
    #expect(Controller.certainRise(ramp) > 0.7)
}

@Test func laMediaDeLaGraficaTambienCuenta() {
    var a = Controller(), b = Controller()
    let cool = snap(55, hot: 80, gpu: 80)
    var heavy = cool
    heavy.gpu = 78
    #expect(rpm(run(&b, heavy, 0...40)) > rpm(run(&a, cool, 0...40)))
}

@Test func detectaUnaAppAtascada() {
    var d = RunawayDetector()
    let stuck = [ProcessUsage(name: "Chrome", cpu: 100), ProcessUsage(name: "kernel_task", cpu: 200)]
    var found: Runaway?
    for t in stride(from: 0.0, through: 890, by: 5) { found = d.update(stuck, at: t) }
    #expect(found == nil)
    _ = d.update([], at: 895)                                  // una pausa corta no reinicia
    for t in stride(from: 900.0, through: 960, by: 5) { found = d.update(stuck, at: t) }
    #expect(found == Runaway(name: "Chrome", minutes: 16))
    #expect(d.update(stuck, at: 5000) == nil)                  // tras un reposo, de cero
}
