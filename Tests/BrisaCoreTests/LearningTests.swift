import Foundation
import Testing
@testable import BrisaCore

/// Mac simulado: más aire, menos grados por vatio.
private func resistance(_ fan: Double) -> Double { 3 - 1.5 * fan }

private func trained(cooling: Double = 1.5, samples: Int = 100) -> ThermalModel {
    var m = ThermalModel()
    for i in 0..<samples {
        let fan = Double(i % 5) / 4, power = 10 + Double(i % 4) * 5
        m.learn(temp: 25 + power * (3 - cooling * fan) * (power > 20 ? 0.8 : 1), power: power, fan: fan)
    }
    return m
}

@Test func aprendeCuantoEnfriaCadaVelocidad() throws {
    var m = ThermalModel()
    for i in 0..<100 {
        let fan = Double(i % 5) / 4
        m.learn(temp: 25 + 20 * resistance(fan), power: 20, fan: fan)
    }
    // 25 + 20·R(0,5) = 70
    let needed = try #require(m.fanNeeded(toHold: 70, power: 20))
    #expect(abs(needed - 0.5) < 0.02)
}

@Test func conMasVatiosPideMasVentilador() throws {
    let m = trained()
    let low = try #require(m.fanNeeded(toHold: 72, power: 20))
    let high = try #require(m.fanNeeded(toHold: 72, power: 30))
    #expect(high > low)
    #expect(m.fanNeeded(toHold: 72, power: 200) == 1)
    #expect(m.fanNeeded(toHold: 72, power: 6) == 0)
}

@Test func noOpinaSinDatosSuficientesNiSiNoTieneSentido() {
    #expect(!trained(samples: 8).isReady)
    #expect(!trained(cooling: -1).isReady)   // "el ventilador calienta": datos malos
    var oneSpeed = ThermalModel()
    for _ in 0..<100 { oneSpeed.learn(temp: 70, power: 20, fan: 0.2) }
    #expect(!oneSpeed.isReady && oneSpeed.progress == 0.5)
}

@Test func soloAprendeDeMomentosEstables() {
    var model = ThermalModel(), window = LearningWindow()
    for t in 0...400 {   // calentándose sin parar
        window.add(time: Double(t), temp: 40 + Double(t) * 0.1, power: 20, fan: 0.5, into: &model)
    }
    #expect(model.samples == 0)
    for t in 401...800 {
        let noise = t.isMultiple(of: 2) ? 2.0 : -2.0
        window.add(time: Double(t), temp: 70 + noise, power: 20 + noise, fan: 0.5, into: &model)
    }
    #expect(model.samples >= 2)
}

@Test func lasVentanasDescartanHuecos() {
    var model = ThermalModel(), window = LearningWindow()
    for t in Array(0...100) + Array(200...300) {
        window.add(time: Double(t), temp: 60, power: 20, fan: 0.5, into: &model)
    }
    #expect(model.samples == 0)
    for t in 301...325 { window.add(time: Double(t), temp: 60, power: 20, fan: 0.5, into: &model) }
    #expect(model.samples == 1)
}

@Test func unTramoViejoNoCuentaNiUnFicheroEstropeadoSeAcepta() throws {
    var m = ThermalModel()
    for _ in 0..<20 { m.learn(temp: 85, power: 20, fan: 0.1) }
    for _ in 0..<20 { m.learn(temp: 55, power: 20, fan: 0.9) }
    #expect(m.isReady)
    for _ in 0..<1600 { m.learn(temp: 55, power: 20, fan: 0.9) }
    #expect(!m.isReady)
    let copy = try JSONDecoder().decode(ThermalModel.self, from: JSONEncoder().encode(m))
    #expect(copy == m)
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(ThermalModel.self, from: Data(#"{"table":[],"samples":3}"#.utf8))
    }
}

@Test func elAprendizajeNoSaltaLaEmergenciaNiLosLimites() {
    var c = Controller()
    c.model = trained()
    let fan = FanReading(rpm: 3000, minRPM: 1199, maxRPM: 7199)
    let d = c.decide(Snapshot(cpuAverage: 60, cpuHottest: 101, fan: fan), context: Context(), mode: .smart, at: 0)
    #expect(d.command == .target(rpm: 7199))
}

@Test func lasCurvasDelUsuarioSeRespetanYSeAcotan() {
    #expect(Curve(start: 10, full: 20) == Curve(start: 35, full: 45))
    #expect(Curve(start: 90, full: 200) == Curve(start: 80, full: 100))
    var c = Controller()
    c.curves[.smart] = Curve(start: 80, full: 95)
    let fan = FanReading(rpm: 1199, minRPM: 1199, maxRPM: 7199)
    let d = c.decide(Snapshot(cpuAverage: 70, cpuHottest: 75, fan: fan), context: Context(), mode: .smart, at: 0)
    #expect(d.command == .target(rpm: 1199))
}

@Test func porEncimaDelObjetivoNuncaBajaElVentilador() {
    var plain = Controller(), learned = Controller()
    learned.model = trained()
    let fan = FanReading(rpm: 3000, minRPM: 1199, maxRPM: 7199)
    let hot = Snapshot(cpuAverage: 80, cpuHottest: 85, fan: fan, power: 30)
    let a = plain.decide(hot, context: Context(), mode: .smart, at: 0)
    let b = learned.decide(hot, context: Context(), mode: .smart, at: 0)
    #expect(a.command == b.command)
}
