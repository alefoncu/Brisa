import Testing
@testable import BrisaCore

@Test func elNivelSigueLaCifraQueSeEnsena() {
    #expect(SensorGroup.Part.battery.level(34.4) == .normal)
    #expect(SensorGroup.Part.battery.level(34.6) == .warm)
    #expect(SensorGroup.Part.battery.level(40) == .hot)
    #expect(SensorGroup.Part.cpu.level(74) == .normal)
    #expect(SensorGroup.Part.cpu.level(90) == .hot)
}

@Test func cadaLimiteCabeEnSuBarra() {
    for part in SensorGroup.Part.allCases {
        #expect(part.limits.warm < part.limits.hot)
        #expect(part.range.contains(part.limits.warm) && part.range.contains(part.limits.hot))
    }
}
