import Foundation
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
    var found: [Runaway] = []
    for t in stride(from: 0.0, through: 890, by: 5) { found = d.update(stuck, at: t) }
    #expect(found.isEmpty)
    _ = d.update([], at: 895)                                  // una pausa corta no reinicia
    for t in stride(from: 900.0, through: 960, by: 5) { found = d.update(stuck, at: t) }
    #expect(found == [Runaway(name: "Chrome", minutes: 16)])
    #expect(d.update(stuck, at: 5000).isEmpty)                  // tras un reposo, de cero
}

@Test func sinNadieDelanteEnfriaAntesSalvoDeNocheOConBateria() {
    func speed(_ context: Context) -> Double {
        var c = Controller()
        return rpm(run(&c, snap(68, hot: 75), 0...40, context))
    }
    let here = speed(Context())
    #expect(speed(Context(away: true)) > here)
    #expect(speed(Context(isNight: true, away: true)) == speed(Context(isNight: true)))
    let battery = Context(onBattery: true, batteryLevel: 0.8)
    var away = battery
    away.away = true
    #expect(speed(away) == speed(battery))
}

@Test func elAmbienteBajaDeprisaYSubeDespacio() {
    var a = AmbientMeter(last: 25), b = AmbientMeter(last: 25)
    var down = 0.0, up = 0.0
    for _ in 0..<600 { down = a.read(20, dt: 1); up = b.read(30, dt: 1) }
    #expect(25 - down > 2 && up - 25 < 1)
    var empty = AmbientMeter()
    #expect(empty.read(nil, dt: 1) == ThermalModel.ambient)
    #expect(empty.read(50, dt: 1) == 35)
}

@Test func elRegistroResumeUnMinutoYNoCreceSinFin() throws {
    var log = DecisionLog(), c = Controller()
    let s = snap(70, hot: 80)
    for t in 0..<10 {
        let d = c.decide(s, context: Context(), mode: .smart, at: Double(t))
        log.add(s, context: Context(), decision: d, mode: .smart, active: true, learned: false)
    }
    let flushed = log.flush(at: Date(timeIntervalSince1970: 0))
    let entry = try #require(flushed)
    #expect(entry.temp == 70 && entry.asked != nil && entry.mode == "smart" && log.count == 0)

    let url = FileManager.default.temporaryDirectory.appending(path: "brisa-\(UUID().uuidString).jsonl")
    let old = URL(fileURLWithPath: url.deletingPathExtension().path + "-anterior.jsonl")
    defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: old) }
    for _ in 0..<3 { DecisionLog.append(entry, to: url, maxBytes: 300) }
    #expect(try String(contentsOf: url, encoding: .utf8).split(separator: "\n").count == 1)
    #expect(try String(contentsOf: old, encoding: .utf8).split(separator: "\n").count == 2)
}

/// Lazo cerrado sencillo: con carga constante, lo aprendido no puede hacer subir y bajar el ventilador.
@Test(arguments: [8.0, 10, 14, 18, 23]) func loAprendidoNoHaceOscilar(watts: Double) {
    var model = ThermalModel()
    for i in 0..<100 {
        let fan = Double(i % 5) / 4
        model.learn(temp: 25 + 20 * (3 - 1.5 * fan), power: 20, fan: fan)
    }
    var c = Controller()
    c.model = model
    var temp = 50.0, speed = 1199.0, tail: [Double] = []
    for t in 0..<1200 {
        let s = Snapshot(cpuAverage: temp, cpuHottest: temp + 8,
                         fan: FanReading(rpm: speed, minRPM: 1199, maxRPM: 7199), power: watts)
        let d = c.decide(s, context: Context(), mode: .smart, at: Double(t))
        if case .target(let v) = d.command { speed = v } else { speed = 1199 }
        temp += (25 + watts * (3 - 1.5 * (speed - 1199) / 6000) - temp) / 60
        if t > 800 { tail.append(speed) }
    }
    #expect(tail.max()! - tail.min()! <= 500)
}

@Test func loAprendidoNoPideAireCuandoSobra() {
    var model = ThermalModel()
    for i in 0..<100 {
        let fan = 0.4 + Double(i % 3) * 0.2
        model.learn(temp: 25 + 20 * (3 - 1.5 * fan), power: 20, fan: fan)
    }
    var plain = Controller(), learned = Controller()
    learned.model = model
    func speed(_ c: inout Controller) -> Double {
        var last = 0.0
        for t in 0...60 {
            let s = Snapshot(cpuAverage: 58, cpuHottest: 70, fan: FanReading(rpm: 1199, minRPM: 1199, maxRPM: 7199), power: 8)
            if case .target(let v) = c.decide(s, context: Context(), mode: .smart, at: Double(t)).command { last = v }
        }
        return last
    }
    #expect(speed(&learned) <= speed(&plain))
}

@Test func calentandoseNoSeFrenaPorOlvidarLoAprendido() {
    var model = ThermalModel()
    for i in 0..<100 {
        let fan = Double(i % 5) / 4
        model.learn(temp: 25 + 20 * (3.4 - 1.5 * fan), power: 20, fan: fan)
    }
    var c = Controller()
    c.model = model
    var speeds: [Double] = []
    for t in 0...80 {
        let temp = 60 + Double(t) * 0.25
        let s = Snapshot(cpuAverage: temp, cpuHottest: temp + 8, fan: FanReading(rpm: speeds.last ?? 1199, minRPM: 1199, maxRPM: 7199), power: 25)
        if case .target(let v) = c.decide(s, context: Context(), mode: .smart, at: Double(t)).command { speeds.append(v) }
    }
    #expect(zip(speeds, speeds.dropFirst()).allSatisfy { $1 >= $0 - 1 })
}

@Test func unaAppLargaNoTapaALaAtascadaYLoDelSistemaNoCuenta() {
    var d = RunawayDetector()
    var found: [Runaway] = []
    let both = [ProcessUsage(name: "Juego", cpu: 300), ProcessUsage(name: "Atascada", cpu: 100),
                ProcessUsage(name: "mds_stores", cpu: 200, isSystem: true)]
    for t in stride(from: 0.0, through: 1000, by: 5) { found = d.update(both, at: t) }
    #expect(Set(found.map(\.name)) == ["Juego", "Atascada"])
}

@Test func potenciaNuncaPideMenosQueAutoConAvisoDeCalor() {
    for temp in stride(from: 45.0, through: 85, by: 5) {
        var a = Controller(), b = Controller()
        let context = Context(pressure: .fair, gpuLoad: 0.9)
        #expect(rpm(run(&b, snap(temp, hot: temp + 8), 0...90, context, .power)) >= rpm(run(&a, snap(temp, hot: temp + 8), 0...90, context)) - 250)   // la franja muerta
    }
}

@Test func elCambioDeModoSeNotaEnseguida() {
    var c = Controller()
    let high = rpm(run(&c, snap(60, hot: 70), 0...30, Context(), .power))
    #expect(rpm(run(&c, snap(60, hot: 70), 31...34, Context(), .quiet)) < high - 1000)
}

@Test func unFalloPasajeroSeReintentaYUnoRepetidoNo() {
    var r = RetryPolicy()
    let tries = [0.0, 5, 20, 90].map { r.failed(at: $0) }
    #expect(tries == [2, 15, 80, nil])
    r.succeeded(at: 100); r.succeeded(at: 131)
    let again = r.failed(at: 200)
    #expect(again == 202)
}

@Test func unVentiladorQueNoRespondeSeAvisaUnaVez() {
    var d = StallDetector()
    var warnings = 0
    for t in 0..<100 where d.update(asked: 6000, actual: 1200, at: Double(t)) { warnings += 1 }
    #expect(warnings == 1)
    let released = d.update(asked: nil, actual: 0, at: 101)
    #expect(!released)
}
