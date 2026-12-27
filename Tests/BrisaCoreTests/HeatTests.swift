import Testing
@testable import BrisaCore

private func snap(_ average: Double, _ hottest: Double) -> Snapshot {
    Snapshot(cpuAverage: average, cpuHottest: hottest)
}

@Test func estadoSegunElCalor() {
    var a = HeatMeter(); #expect(a.read(snap(63, 80)) == .good)
    var b = HeatMeter(); #expect(b.read(snap(76, 82)) == .hot)
    var c = HeatMeter(); #expect(c.read(snap(60, 86)) == .hot)
    var d = HeatMeter(); #expect(d.read(snap(60, 100)) == .veryHot)
    var e = HeatMeter(); #expect(e.read(snap(60, 96)) != .veryHot)
    for _ in 0..<3 { _ = e.read(snap(60, 96)) }
    #expect(e.state == .veryHot)
}

@Test func elEstadoNoParpadea() {
    var m = HeatMeter()
    #expect(m.read(snap(76, 82)) == .hot)
    for _ in 0..<60 { _ = m.read(snap(72, 78)) }
    #expect(m.state == .hot)
    for _ in 0..<60 { _ = m.read(snap(65, 75)) }
    #expect(m.state == .good)
}

@Test func muyCalienteSeMantieneHastaBajarDe88() {
    var m = HeatMeter()
    _ = m.read(snap(70, 101))
    #expect(m.read(snap(70, 90)) == .veryHot)
    #expect(m.read(snap(70, 87)) != .veryHot)
}

@Test func unPicoSueltoNoCambiaElEstado() {
    var m = HeatMeter()
    _ = m.read(snap(60, 70))
    #expect(m.read(snap(62, 90)) == .good)
}
