import Testing
@testable import BrisaCore

/// Mac simulado: se calienta con la carga y se enfría con el ventilador.
private func trained(cooling: Double = 1.2, samples: Int = 600) -> ThermalModel {
    var m = ThermalModel()
    for i in 0..<samples {
        let load = Double(i % 11) / 10, fan = Double(i % 7) / 6, temp = 45 + Double(i % 13) * 3
        let t = (temp - 30) / 100
        m.learn(temp: temp, slope: 0.05 + 0.8 * load - 0.3 * t - cooling * fan * t, load: load, fan: fan)
    }
    return m
}

@Test func recuperaLosCoeficientesDelMacSimulado() throws {
    let k = try #require(trained().coefficients)
    for (value, expected) in zip(k, [0.05, 0.8, -0.3, -1.2]) { #expect(abs(value - expected) < 0.02) }
}

@Test func conMasCargaPideMasVentilador() throws {
    let m = trained()
    let low = try #require(m.fanNeeded(toHold: 72, load: 0.3))
    let high = try #require(m.fanNeeded(toHold: 72, load: 0.6))
    #expect(high > low)
}

@Test func noOpinaSinDatosSuficientesNiSiNoTieneSentido() {
    #expect(trained(samples: 100).coefficients == nil)
    #expect(trained(cooling: -1).coefficients == nil)   // "el ventilador calienta": datos malos
    #expect(ThermalModel().fanNeeded(toHold: 72, load: 0.5) == nil)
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

@Test func lasVentanasDescartanHuecos() {
    var model = ThermalModel(), window = LearningWindow()
    for t in [0.0, 1, 2, 60, 61, 62] { window.add(time: t, temp: 60, load: 0.5, fan: 0.5, into: &model) }
    #expect(model.samples == 0)
    for t in 63...75 { window.add(time: Double(t), temp: 60, load: 0.5, fan: 0.5, into: &model) }
    #expect(model.samples == 1)
}

@Test func sinTrabajoIntensoOConRuidoNoOpina() {
    var light = ThermalModel(), noisy = ThermalModel()
    for i in 0..<600 {
        let fan = Double(i % 7) / 6, temp = 45 + Double(i % 13) * 3, t = (temp - 30) / 100
        let load = Double(i % 11) / 25                      // nunca pasa de 0,4
        light.learn(temp: temp, slope: 0.05 + 0.8 * load - 0.3 * t - 1.2 * fan * t, load: load, fan: fan)
        let heavy = Double(i % 11) / 10
        let noise = i % 2 == 0 ? 1.5 : -1.5
        noisy.learn(temp: temp, slope: 0.05 + 0.8 * heavy - 0.3 * t - 1.2 * fan * t + noise, load: heavy, fan: fan)
    }
    #expect(light.coefficients == nil)
    #expect(noisy.coefficients == nil)
}

@Test func porEncimaDelObjetivoNuncaBajaElVentilador() {
    var plain = Controller(), learned = Controller()
    learned.model = trained()
    let fan = FanReading(rpm: 3000, minRPM: 1199, maxRPM: 7199)
    let hot = Snapshot(cpuAverage: 80, cpuHottest: 85, fan: fan)
    let a = plain.decide(hot, context: Context(), mode: .smart, at: 0)
    let b = learned.decide(hot, context: Context(), mode: .smart, at: 0)
    #expect(a.command == b.command)
}
