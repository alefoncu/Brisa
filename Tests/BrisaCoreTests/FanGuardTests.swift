import Testing
@testable import BrisaCore

private final class FakeMac: FanHardware {
    var temp: Double? = 60
    var forced = false
    var rpmTarget = 1199.0
    var acceptsWrites = true
    var forcedMarker = false
    var writes = 0
    var releases = 0

    func limits() -> (min: Double, max: Double)? { (1199, 7199) }
    func hottest() -> Double? { temp }
    func target() -> Double? { rpmTarget }
    func isForced() -> Bool? { forced }
    func force(rpm: Double) -> Bool {
        guard acceptsWrites else { return false }
        forced = true; rpmTarget = rpm; writes += 1
        return true
    }
    func release() -> Bool {
        releases += 1
        guard acceptsWrites else { return false }
        forced = false
        return true
    }
}

private func controlling(_ mac: FakeMac, rpm: Double = 3000) -> FanGuard<FakeMac> {
    var g = FanGuard(hardware: mac)
    #expect(g.request(rpm: rpm, now: 0) == .ok)
    return g
}

@Test func fijaDentroDeLosLimites() {
    let mac = FakeMac()
    var g = controlling(mac, rpm: 100)
    #expect(mac.rpmTarget == 1199)
    #expect(g.request(rpm: 99999, now: 1) == .ok)
    #expect(mac.rpmTarget == 7199)
}

@Test func sinLatidoVuelveAMacOS() {
    let mac = FakeMac()
    var g = controlling(mac)
    g.tick(now: 5)
    #expect(mac.forced)
    g.tick(now: 5.5)
    #expect(!mac.forced && !g.isControlling && !mac.forcedMarker)
}

@Test func peticionAbsurdaSuelta() {
    let mac = FakeMac()
    var g = controlling(mac)
    #expect(g.request(rpm: .nan, now: 1) == .invalid)
    #expect(!mac.forced)
}

@Test func sinSensoresSuelta() {
    let mac = FakeMac()
    var g = controlling(mac)
    mac.temp = nil
    g.tick(now: 1)
    #expect(!mac.forced)
    #expect(g.request(rpm: 3000, now: 2) == .noSensors)
}

@Test func calorExtremoMandaSobreLaApp() {
    let mac = FakeMac()
    var g = controlling(mac)
    mac.temp = 101
    g.tick(now: 1)
    #expect(mac.rpmTarget == 7199)
    #expect(g.request(rpm: 1200, now: 2) == .ok)
    #expect(mac.rpmTarget == 7199)
    mac.temp = 90
    g.tick(now: 3)
    #expect(mac.rpmTarget == 7199)
    mac.temp = 80
    g.tick(now: 4)
    #expect(mac.rpmTarget == 1200)
}

@Test func noPisaAOtroPrograma() {
    let mac = FakeMac()
    mac.forced = true
    mac.rpmTarget = 5000
    var g = FanGuard(hardware: mac)
    #expect(g.request(rpm: 3000, now: 0) == .otherController)
    g.tick(now: 1)
    #expect(mac.writes == 0 && mac.releases == 0 && mac.rpmTarget == 5000)
}

@Test func siMacOSCambiaLaVelocidadSeCorrigeSinApagarse() {
    let mac = FakeMac()
    var g = controlling(mac)
    mac.rpmTarget = 1200
    #expect(g.request(rpm: 3000, now: 1) == .ok)
    mac.rpmTarget = 1200
    g.tick(now: 2)
    #expect(mac.forced && g.isControlling && mac.rpmTarget == 3000 && mac.releases == 0)
}

@Test func escrituraRechazadaSeComunica() {
    let mac = FakeMac()
    mac.acceptsWrites = false
    var g = FanGuard(hardware: mac)
    #expect(g.request(rpm: 3000, now: 0) == .writeFailed)
    #expect(!g.isControlling)
}

@Test func liberacionFallidaSeReintenta() {
    let mac = FakeMac()
    var g = controlling(mac)
    mac.acceptsWrites = false
    g.release()
    #expect(mac.forced && mac.forcedMarker)
    mac.acceptsWrites = true
    g.tick(now: 1)
    #expect(!mac.forced && !mac.forcedMarker)
}

@Test func trasUnCierreBruscoLibera() {
    let mac = FakeMac()
    mac.forced = true
    mac.forcedMarker = true
    var g = FanGuard(hardware: mac)
    g.recover()
    #expect(!mac.forced)
}

@Test func arrancarSinMarcaNoTocaNada() {
    let mac = FakeMac()
    mac.forced = true
    var g = FanGuard(hardware: mac)
    g.recover()
    #expect(mac.forced && mac.releases == 0)
}

@Test func recuperaElMandoSinEsperarCuandoMacOSLoQuita() {
    let mac = FakeMac()
    var g = controlling(mac)
    mac.forced = false
    mac.rpmTarget = 0
    let held = g.reassert(now: 0.05)
    #expect(held)
    #expect(mac.forced && mac.rpmTarget == 3000 && mac.releases == 0)
    mac.forced = false
    g.tick(now: 1)
    #expect(mac.forced && g.isControlling && mac.releases == 0)
}

@Test func sinLatidoNoInsiste() {
    let mac = FakeMac()
    var g = controlling(mac)
    mac.forced = false
    g.reassert(now: 6)
    #expect(!mac.forced && mac.writes == 1)
    g.tick(now: 6)
    #expect(!g.isControlling)
}
