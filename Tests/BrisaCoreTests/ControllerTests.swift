import Testing
@testable import BrisaCore

private func snap(_ avg: Double, hot: Double? = nil, battery: Double = 30, rpm: Double = 1199) -> Snapshot {
    Snapshot(cpuAverage: avg, cpuHottest: hot ?? avg + 12, battery: battery,
             fan: FanReading(rpm: rpm, minRPM: 1199, maxRPM: 7199))
}

private func rpm(_ d: Decision) -> Double? {
    if case .target(let v) = d.command { return v }
    return nil
}

/// Deja estabilizar el controlador con la misma lectura.
private func settle(_ s: Snapshot, _ mode: Mode, _ context: Context = Context()) -> Decision {
    var c = Controller()
    var d = c.decide(s, context: context, mode: mode, at: 0)
    for t in 1...60 { d = c.decide(s, context: context, mode: mode, at: Double(t)) }
    return d
}

@Test func sinDatosSueltaElControl() {
    var c = Controller()
    #expect(c.decide(nil, context: Context(), mode: .smart, at: 0).command == .release)
    let sinVentilador = Snapshot(cpuAverage: 60, cpuHottest: 70)
    #expect(c.decide(sinVentilador, context: Context(), mode: .power, at: 1).command == .release)
    #expect(c.decide(snap(.nan, hot: 70), context: Context(), mode: .smart, at: 2).command == .release)
}

@Test func modoMacOSNuncaDaOrdenes() {
    #expect(settle(snap(90, hot: 110), .system).command == .release)
}

@Test(arguments: [Mode.smart, .quiet, .power])
func emergenciaVaAlMaximoSinSuavizarNiAtender(mode: Mode) {
    var c = Controller()
    let quiet = Context(inCall: true, isNight: true)
    let d = c.decide(snap(60, hot: 101), context: quiet, mode: mode, at: 0)
    #expect(rpm(d) == 7199)
    #expect(d.reason == .emergency)
}

@Test func emergenciaTieneHisteresis() {
    var c = Controller()
    _ = c.decide(snap(60, hot: 101), context: Context(), mode: .smart, at: 0)
    #expect(c.decide(snap(60, hot: 90), context: Context(), mode: .smart, at: 1).reason == .emergency)
    #expect(c.decide(snap(60, hot: 80), context: Context(), mode: .smart, at: 2).reason != .emergency)
}

@Test func siempreDentroDeLosLimitesDelVentilador() {
    var c = Controller()
    var time = 0.0
    for temp in stride(from: 16.0, to: 129, by: 3.7) {
        for mode in Mode.allCases {
            time += 1
            if let v = rpm(c.decide(snap(temp), context: Context(cpuLoad: 1), mode: mode, at: time)) {
                #expect(v >= 1199 && v <= 7199)
            }
        }
    }
}

@Test func subeDeFormaSuaveYBajaMasDespacio() {
    var c = Controller()
    let up = c.decide(snap(80, hot: 84), context: Context(), mode: .smart, at: 0)
    #expect(rpm(up)! <= 1199 + 600)
    var d = up
    for t in 1...20 { d = c.decide(snap(80, hot: 84), context: Context(), mode: .smart, at: Double(t)) }
    let high = rpm(d)!
    let down = c.decide(snap(40), context: Context(), mode: .smart, at: 21)
    #expect(high - rpm(down)! <= 100.001)
}

@Test func seAnticipaCuandoLaTemperaturaSube() {
    var rising = Controller()
    var d = rising.decide(snap(52), context: Context(), mode: .smart, at: 0)
    for t in 1...8 { d = rising.decide(snap(52 + Double(t)), context: Context(), mode: .smart, at: Double(t)) }
    #expect(d.reason == .anticipating)
    #expect(rpm(d)! > rpm(settle(snap(60), .smart))!)
}

@Test func llamadaYNocheBajanElRuidoSoloSiNoHaceCalor() {
    let normal = rpm(settle(snap(70), .smart))!
    #expect(rpm(settle(snap(70), .smart, Context(inCall: true)))! < normal)
    #expect(rpm(settle(snap(70), .smart, Context(isNight: true)))! < normal)
    let hot = settle(snap(75, hot: 90), .smart)
    #expect(settle(snap(75, hot: 90), .smart, Context(inCall: true)).command == hot.command)
}

@Test func losModosSeOrdenanPorAire() {
    let s = snap(68)
    #expect(rpm(settle(s, .quiet))! < rpm(settle(s, .smart))!)
    #expect(rpm(settle(s, .smart))! < rpm(settle(s, .power))!)
}

@Test(arguments: [60.0, 68, 76, 80]) func silencioNuncaPideMasQueInteligente(temp: Double) {
    for context in [Context(inCall: true), Context(isNight: true)] {
        let s = snap(temp, hot: 82)
        #expect(rpm(settle(s, .quiet, context))! <= rpm(settle(s, .smart, context))!)
    }
}

@Test func trasElReposoNoArrastraHistorial() {
    var c = Controller()
    for t in 0...8 { _ = c.decide(snap(40 + Double(t)), context: Context(), mode: .smart, at: Double(t)) }
    #expect(c.decide(snap(80, hot: 85), context: Context(), mode: .smart, at: 500).slope == 0)
}

@Test func procesosSeAgrupanYOrdenan() {
    let out = " 50.0 node\n 30.5 clang\n 40.0 clang\n 99.0 ps\n  0.2 idle\n"
    #expect(ProcessUsage.parse(out, limit: 3).map(\.name) == ["clang", "node"])
}

@Test func elRuidoDelSensorNoMueveElVentilador() {
    var c = Controller()
    var values: [Double] = []
    for t in 0...120 {
        let temp = t.isMultiple(of: 2) ? 66.0 : 74.0
        if let v = rpm(c.decide(snap(temp), context: Context(), mode: .smart, at: Double(t))), t > 60 { values.append(v) }
    }
    #expect(values.max()! - values.min()! <= 300)
}
