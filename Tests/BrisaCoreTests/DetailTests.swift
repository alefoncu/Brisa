import Testing
@testable import BrisaCore

@Test func agrupaSensoresPorPieza() {
    let groups = SensorGroup.group(["Tp01": 70, "Te04": 80, "Tg0f": 60, "TB0T": 34, "TH0x": 45, "TaMP": 40, "Tp02": 0])
    #expect(groups.map(\.part) == [.cpu, .gpu, .ssd, .battery])
    #expect(groups.first?.average == 75)
    #expect(groups.first?.hottest == 80)
}

@Test func sumaLosAyudantesDeUnaApp() {
    let out = """
     10,0 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome
      5.0 /Applications/Google Chrome.app/Contents/Frameworks/X.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper
      3.0 /usr/libexec/logd
    """
    let top = ProcessUsage.parse(out, limit: 5)
    #expect(top.map(\.name) == ["Google Chrome", "logd"])
    #expect(top[0].cpu == 15)
    #expect(top[0].count == 2)
    #expect(top[0].appPath == "/Applications/Google Chrome.app")
}
