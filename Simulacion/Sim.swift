// Simulador de flota: ejecuta el código real de BrisaCore sobre Macs ficticios.
// La física es un modelo de dos masas calibrado a ojo con pocas horas de un MacBook Pro M2:
// sirve para encontrar fallos de lógica, no para predecir grados exactos.
import Foundation

struct RNG: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func u() -> Double { Double(next() >> 11) * 0x1p-53 }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * u() }
    mutating func chance(_ p: Double) -> Bool { u() < p }
    /// Aproximación barata de la normal: se piden miles de millones.
    mutating func gauss(_ sd: Double) -> Double { sd * (u() + u() + u() - 1.5) * 2 }
}

enum Activity: Int, CaseIterable { case idle, light, background, compile, video, game, max, call, stuck }
enum Persona: Int, CaseIterable { case office, developer, editor, gamer, student, designer, alwaysOn, casual, hotClimate, commuter }

let fanMin = 1199.0, fanMax = 7199.0

final class FakeFan: FanHardware {
    var temp = 40.0, forced = false, goal = 0.0, marker = false, rejects = false, sensorsDown = false
    func limits() -> (min: Double, max: Double)? { (fanMin, fanMax) }
    func hottest() -> Double? { sensorsDown ? nil : temp }
    func target() -> Double? { goal }
    func isForced() -> Bool? { forced }
    func force(rpm: Double) -> Bool { if rejects { return false }; forced = true; goal = rpm; return true }
    func release() -> Bool { forced = false; return true }
    var forcedMarker: Bool { get { marker } set { marker = newValue } }
}

struct Stats: Codable {
    var mac = 0, persona = "", arm = "", mode = "", climate = 0.0
    var seconds = 0.0, activeSeconds = 0.0, batterySeconds = 0.0
    var sumTemp = 0.0, sumRPM = 0.0, sumPower = 0.0, fanEnergyWh = 0.0
    var over95 = 0.0, over100 = 0.0, throttled = 0.0, fanAbove5000 = 0.0, fanStopped = 0.0
    var noisyCall = 0.0, callSeconds = 0.0, noisyNight = 0.0, nightSeconds = 0.0
    var emergencies = 0, spinUps = 0, reversals = 0, releases = 0, heatAlerts = 0
    var runawayTrue = 0, runawayFalse = 0, stuckEpisodes = 0, stuckNoisy = 0
    var reasons: [String: Double] = [:]
    var anomalies: [String: Double] = [:]
    var examples: [String] = []
    var learnedDay: Int? = nil, modelLostDays = 0, readyDays = 0, modelSamples = 0
    var yearly: [[Double]] = []   // por año: temp media, rpm media, s>95, s frenado
}

struct Mac {
    var rng: RNG
    let id: Int, persona: Persona
    let climate: Double          // temperatura media anual de su entorno
    let coolingQuality: Double   // variación entre unidades
    let mode: Mode
    let usesLearning: Bool
    var curves: [Mode: Curve] = [:]

    init(id: Int, seed: UInt64) {
        rng = RNG(s: seed &+ UInt64(id) &* 7919)
        self.id = id
        persona = Persona(rawValue: id % Persona.allCases.count)!
        climate = persona == .hotClimate ? rng.range(27, 31) : rng.range(18, 25)
        coolingQuality = rng.range(0.9, 1.12)
        let m = rng.u()
        mode = m < 0.68 ? .smart : m < 0.82 ? .quiet : m < 0.96 ? .power : .system
        usesLearning = rng.chance(0.9)
        if rng.chance(0.15) { curves[mode == .system ? .smart : mode] = Curve(start: rng.range(35, 80), full: rng.range(45, 100)) }
    }
}

/// arm: "brisa", "sinAprender" o "macos".
struct Sim {
    var mac: Mac
    let arm: String
    var trace: ((String) -> Void)? = nil

    mutating func run(days: Int, firstTraceDay: Int = -1, traceSeconds: Int = 0) -> Stats {
        var st = Stats()
        st.mac = mac.id; st.persona = "\(mac.persona)"; st.arm = arm; st.mode = mac.mode.rawValue; st.climate = mac.climate
        var rng = mac.rng                              // el guion: horarios, actividades, entorno
        var noise = RNG(s: mac.rng.s &* 31 &+ 17)     // el ruido de cada segundo

        // App
        var controller = Controller(); controller.curves = mac.curves
        var heatMeter = HeatMeter(), ambientMeter = AmbientMeter(), runaway = RunawayDetector()
        var model = ThermalModel(), window = LearningWindow(), log = DecisionLog()
        var fanGuard = FanGuard(hardware: FakeFan())
        let hw = fanGuard.hardware
        var lastSample = -1e9, warnedHot = false, ticks = 0
        var warned: [String: Double] = [:]
        let learning = arm == "brisa" && mac.usesLearning
        let mode: Mode = arm == "macos" ? .system : mac.mode

        // Física
        var sink = mac.climate + 8, die = mac.climate + 12, rpm = 0.0, battery = 0.9
        var clock = 0.0            // segundos de tiempo real desde el día 0 (incluye reposo)
        var autoOn = false, coldLoud = 0.0, nightLoud = 0.0
        var fanDirection = 0, extremeRPM = 0.0, wasSpinning = false, hotSince = -1.0
        var wasEmergency = false, restFlips: [Double] = []
        var yearAcc = [0.0, 0.0, 0.0, 0.0, 0.0]
        var reasonTime: [Reason: Double] = [:]

        func note(_ key: String, _ amount: Double = 1, _ example: @autoclosure () -> String = "") {
            let first = st.anomalies[key] == nil
            st.anomalies[key, default: 0] += amount
            if first { let e = example(); if !e.isEmpty { st.examples.append("\(key) | \(e)") } }
        }

        for day in 0..<days {
            let yearFrac = Double(day % 365) / 365
            let season = 6 * sin(2 * .pi * (yearFrac - 0.25))
            let heatwave = rng.chance(yearFrac > 0.45 && yearFrac < 0.7 ? 0.08 : 0.003) ? rng.range(5, 12) : 0
            // Polvo acumulado; algunas veces se limpia.
            let dust = 1 + 0.28 * min(1, Double(day % (mac.id % 3 == 0 ? 700 : 2400)) / 1800)
            let batteryWh = 58 * (1 - 0.04 * Double(day) / 365)
            let weekend = day % 7 >= 5

            var sessions: [(start: Double, hours: Double)] = []
            switch mac.persona {
            case .alwaysOn: sessions = [(0, 24)]
            case .casual: if rng.chance(0.6) { sessions = [(rng.range(17, 22), rng.range(0.5, 3))] }
            case .gamer: sessions = [(rng.range(9, 12), weekend ? 4 : 1), (rng.range(18, 22), rng.range(2, 5))]
            case .developer: if !weekend || rng.chance(0.3) { sessions = [(9, 4.5), (15, 4), (22, rng.chance(0.3) ? 2.5 : 0)] }
            default: if !weekend || rng.chance(0.35) { sessions = [(rng.range(8, 10), rng.range(3, 5)), (rng.range(14.5, 16), rng.range(2, 4.5))] }
            }
            for session in sessions where session.hours > 0.1 {
                let begin = Double(day) * 86400 + session.start * 3600
                if begin > clock {
                    // Reposo: el Mac se enfría y la app no corre.
                    let k = exp(-(begin - clock) / 900)
                    let amb = mac.climate + season + heatwave
                    sink = amb + (sink - amb) * k; die = amb + (die - amb) * k
                    if begin - clock > 3600 { battery = min(1, battery + (mac.persona == .student ? 0.3 : 0.8)) }
                    clock = begin; rpm = 0
                    fanGuard.tick(now: clock)   // al despertar, el componente ve que no hubo latido
                }
                let end = begin + session.hours * 3600
                let restart = rng.chance(0.05)
                if restart {   // la app se abre de nuevo; el modelo se guarda en disco
                    controller = Controller(); controller.curves = mac.curves
                    heatMeter = HeatMeter(); runaway = RunawayDetector(); window = LearningWindow(); warned = [:]
                    ambientMeter = AmbientMeter(last: ambientMeter.value)
                    model = try! JSONDecoder().decode(ThermalModel.self, from: JSONEncoder().encode(model))
                }
                // Dónde está y qué enchufe tiene en esta sesión.
                var unplugged = rng.chance([.student: 0.7, .commuter: 0.75, .casual: 0.5, .office: 0.2, .developer: 0.15][mac.persona] ?? 0.08)
                var place = mac.climate + season * 0.5 + heatwave + rng.gauss(1.5)
                if rng.chance(mac.persona == .commuter ? 0.12 : 0.02) { place = rng.range(32, 43) }   // al sol o en el coche
                if rng.chance(mac.persona == .commuter ? 0.05 : 0.01) { place = rng.range(5, 12) }     // terraza en invierno
                let softSurface = rng.chance(mac.persona == .student ? 0.2 : 0.05)                   // cama o sofá
                let lowPower = unplugged && rng.chance(0.15)

                var activity = Activity.idle, activityEnd = clock, away = false, stuckFrom = -1.0
                var stuckNoisyCounted = false
                while clock < end {
                    if clock >= activityEnd {
                        let w: [Double]   // idle light background compile video game max call stuck
                        switch mac.persona {
                        case .office: w = [20, 45, 10, 1, 1, 0, 1, 20, 2]
                        case .developer: w = [8, 25, 18, 28, 1, 1, 6, 10, 3]
                        case .editor: w = [8, 20, 10, 2, 35, 1, 18, 4, 2]
                        case .gamer: w = [8, 18, 6, 1, 3, 55, 4, 3, 2]
                        case .student: w = [20, 48, 8, 4, 2, 6, 1, 10, 1]
                        case .designer: w = [10, 35, 12, 1, 22, 1, 8, 9, 2]
                        case .alwaysOn: w = [40, 5, 35, 6, 6, 0, 3, 0, 5]
                        case .casual: w = [30, 55, 4, 0, 2, 6, 0, 2, 1]
                        case .hotClimate: w = [15, 40, 15, 6, 4, 8, 3, 8, 1]
                        case .commuter: w = [20, 45, 8, 3, 4, 3, 2, 14, 1]
                        }
                        var pick = rng.u() * w.reduce(0, +), i = 0
                        while pick > w[i] { pick -= w[i]; i += 1 }
                        activity = Activity(rawValue: i)!
                        let minutes: Double = [.compile: rng.range(1, 12), .call: rng.range(10, 75), .game: rng.range(20, 150),
                                               .stuck: rng.range(10, 600), .max: rng.range(3, 45)][activity] ?? rng.range(3, 50)
                        activityEnd = clock + minutes * 60
                        away = [.idle, .background, .stuck].contains(activity) && rng.chance(0.45) || (mac.persona == .alwaysOn && rng.chance(0.8))
                        stuckFrom = activity == .stuck ? clock : -1
                        if stuckFrom >= 0 { st.stuckEpisodes += 1; stuckNoisyCounted = false }
                    }
                    let dt = 1.0
                    clock += dt; st.seconds += dt
                    let hour = clock.truncatingRemainder(dividingBy: 86400) / 3600
                    let night = hour >= 23 || hour < 8
                    let inCall = activity == .call

                    // Potencia pedida por el trabajo
                    var (power, cpu, gpu): (Double, Double, Double)
                    switch activity {
                    case .idle: (power, cpu, gpu) = (3.5, 0.05, 0.02)
                    case .light: (power, cpu, gpu) = (8, 0.18, 0.08)
                    case .background: (power, cpu, gpu) = (13, 0.4, 0.05)
                    case .compile: (power, cpu, gpu) = (23, 0.92, 0.06)
                    case .video: (power, cpu, gpu) = (22, 0.65, 0.75)
                    case .game: (power, cpu, gpu) = (25, 0.45, 0.93)
                    case .max: (power, cpu, gpu) = (31, 1, 0.95)
                    case .call: (power, cpu, gpu) = (13, 0.35, 0.18)
                    case .stuck: (power, cpu, gpu) = (14, 0.22, 0.05)
                    }
                    // Vida real: ráfagas cortas y ruido.
                    if noise.chance(0.004) { power += noise.range(5, 14); cpu = min(1, cpu + 0.5) }
                    power = max(2.5, power * (1 + noise.gauss(0.09))); cpu = min(1, max(0, cpu + noise.gauss(0.05))); gpu = min(1, max(0, gpu + noise.gauss(0.03)))
                    if lowPower { power *= 0.72 }

                    // macOS frena el chip si se pasa
                    let trueHot = die + 9 + 0.22 * power
                    let pressure: ProcessInfo.ThermalState = trueHot > 112 ? .critical : trueHot > 105 ? .serious : trueHot > 97 ? .fair : .nominal
                    if pressure == .serious { power *= 0.75; st.throttled += dt; yearAcc[3] += dt }
                    if pressure == .critical { power *= 0.55; st.throttled += dt; yearAcc[3] += dt }

                    // Batería
                    if unplugged && battery <= 0.05 { unplugged = false }
                    let onBattery = unplugged && battery > 0.03
                    var charging = false
                    if onBattery { battery -= (power + 4 + rpm / 7199 * 1.8) * dt / 3600 / batteryWh; st.batterySeconds += dt }
                    else if battery < 0.99 { charging = true; battery = min(1, battery + 45 * dt / 3600 / batteryWh) }
                    let batteryTemp = place + (sink - place) * 0.25 + (charging ? 6 : 1)

                    // Física térmica
                    let f = rpm < 100 ? -0.25 : (rpm - fanMin) / (fanMax - fanMin)
                    let resistance = (f < 0 ? 4.4 : 1.9 + 1.6 * pow(1 - f, 1.5)) * mac.coolingQuality * dust * (softSurface ? 1.18 : 1)
                    let heatIn = power + (charging ? 3 : 0)
                    sink += (place + heatIn * max(0.3, resistance - 0.95) - sink) * dt / 110
                    die += (sink + heatIn * 0.95 - die) * dt / 7

                    // Sensores
                    let avg = die + noise.gauss(1.3)
                    let hot = die + 9 + 0.22 * power + noise.gauss(1.5)
                    let gpuT = die - 6 + 14 * gpu + noise.gauss(1)
                    let skin = place + (sink - place) * 0.12 + noise.gauss(0.2)
                    let dropout = noise.chance(0.00002)
                    let snapshot: Snapshot? = dropout ? nil : Snapshot(
                        cpuAverage: avg, cpuHottest: hot, gpu: gpuT, gpuHottest: gpuT + 7 * gpu, battery: batteryTemp,
                        fan: FanReading(rpm: max(0, rpm + (rpm > 0 ? noise.gauss(25) : 0)), minRPM: fanMin, maxRPM: fanMax),
                        power: power + 3 + noise.gauss(0.8), skin: skin)

                    // ---- Monitor.sample (mismo orden que la app) ----
                    let ambient = ambientMeter.read(snapshot?.skin, dt: clock - lastSample, watts: snapshot?.power)
                    let context = Context(cpuLoad: cpu, inCall: inCall, isNight: night, isCharging: charging,
                                          lowPower: lowPower, pressure: pressure, gpuLoad: gpu, onBattery: onBattery,
                                          batteryLevel: max(0, battery), away: away, ambient: ambient)
                    if let s = snapshot {
                        let heat = heatMeter.read(s, dt: clock - lastSample)
                        if heat == .good { warnedHot = false }
                        if !warnedHot && heatMeter.veryHotSeconds >= 60 { warnedHot = true; st.heatAlerts += 1 }
                        if let fan = s.fan, fan.rpm >= 100, let watts = s.power, !charging, pressure == .nominal {
                            let fraction = min(1, max(0, (fan.rpm - fanMin) / (fanMax - fanMin)))
                            window.add(time: clock, temp: s.chip, power: watts, fan: fraction, ambient: ambient, into: &model)
                        }
                    }
                    lastSample = clock
                    if ticks % 5 == 0 {
                        var processes: [ProcessUsage] = []
                        if activity == .stuck { processes.append(ProcessUsage(name: "atascada", cpu: noise.range(85, 105))) }
                        if activity == .compile { processes.append(ProcessUsage(name: "compilador", cpu: noise.range(200, 700))) }
                        if activity == .video { processes.append(ProcessUsage(name: "editor", cpu: noise.range(150, 500))) }
                        if activity == .game { processes.append(ProcessUsage(name: "juego", cpu: noise.range(120, 350))) }
                        if activity == .max { processes.append(ProcessUsage(name: "render", cpu: 780)) }
                        if activity == .call { processes.append(ProcessUsage(name: "videollamada", cpu: noise.range(40, 130))) }
                        if activity == .background { processes.append(ProcessUsage(name: "copia", cpu: noise.range(60, 180))) }
                        // Como Monitor.watch: ni la que está delante ni durante una llamada.
                        let wait = away ? RunawayDetector.awayDuration : RunawayDetector.duration
                        let found = runaway.update(processes, at: clock, duration: wait)
                        let front: String? = away ? nil : [Activity.compile: "compilador", .video: "editor", .game: "juego",
                                                           .max: "render", .call: "videollamada"][activity]
                        if !inCall, let s = snapshot {
                            let noisy = s.fan.map { $0.rpm > $0.minRPM + 300 } ?? false
                            if noisy || heatMeter.state != .good,
                               let app = found.first(where: { $0.name != front && clock - (warned[$0.name] ?? -.infinity) > 21_600 }) {
                                warned[app.name] = clock
                                if app.name == "atascada" { st.runawayTrue += 1 }
                                else { st.runawayFalse += 1; note("avisoAtascadaLegitima:\(app.name)", 1, "dia \(day) min \(app.minutes)") }
                            }
                        }
                    }
                    ticks += 1
                    if stuckFrom >= 0 && clock - stuckFrom > 900 && rpm > 1500 && !stuckNoisyCounted { st.stuckNoisy += 1; stuckNoisyCounted = true }

                    controller.model = learning ? model : nil
                    let decision = controller.decide(snapshot, context: context, mode: mode, at: clock)

                    // Componente y ventilador
                    hw.temp = hot; hw.sensorsDown = dropout
                    var macAuto = false
                    let appAlive = !noise.chance(0.000005)
                    if noise.chance(0.03) && hw.forced { hw.forced = false }   // macOS intenta recuperar
                    if appAlive, case .target(let v) = decision.command {
                        let status = fanGuard.request(rpm: v, now: clock)
                        if status != .ok { note("componente:\(status)", 1, "dia \(day) t=\(Int(hot))") }
                    } else if appAlive { fanGuard.release() }
                    fanGuard.tick(now: clock)
                    if hw.forced { } else { macAuto = true }
                    // Curva aproximada de macOS: tarde y tranquila.
                    if die > 70 { autoOn = true } else if die < 56 { autoOn = false }
                    let goal = macAuto ? (autoOn ? fanMin + min(1, max(0, (die - 74) / 26)) * (fanMax - fanMin) : 0) : hw.goal
                    let rate = goal > rpm ? 1400.0 : 700.0
                    rpm = goal > rpm ? min(goal, rpm + rate * dt) : max(goal, rpm - rate * dt)
                    if goal > 0 && rpm < fanMin { rpm = fanMin * 0.9 }

                    if day % 30 == 0, let s = snapshot {
                        log.add(s, context: context, decision: decision, mode: mode, active: hw.forced, learned: learning && model.isReady)
                        if log.count >= 60 {
                            if let e = log.flush(at: Date(timeIntervalSince1970: clock)), e.temp.isNaN { note("registroNaN") }
                        }
                    }
                    trace?("d\(day) h\(String(format: "%.3f", hour)) \(activity) P=\(Int(power)) avg=\(Int(avg)) hot=\(Int(hot)) sink=\(Int(sink)) rpm=\(Int(rpm)) pide=\(decision.command) \(decision.reason) bat=\(Int(battery*100))\(onBattery ? "B" : "")\(away ? " away" : "")\(night ? " noche" : "")")

                    // ---- Métricas y comprobaciones ----
                    st.sumTemp += die; st.sumRPM += rpm; st.sumPower += power
                    st.fanEnergyWh += pow(rpm / fanMax, 3) * 1.8 * dt / 3600
                    yearAcc[0] += die; yearAcc[1] += rpm; yearAcc[4] += dt
                    if trueHot > 95 { st.over95 += dt; yearAcc[2] += dt }
                    if trueHot > 100 { st.over100 += dt }
                    if rpm > 5000 { st.fanAbove5000 += dt }
                    if rpm < 100 { st.fanStopped += dt }
                    if inCall { st.callSeconds += dt; if rpm > 3500 { st.noisyCall += dt } }
                    if night { st.nightSeconds += dt; if rpm > 3500 { st.noisyNight += dt } }
                    if hw.forced { st.activeSeconds += dt }
                    reasonTime[decision.reason, default: 0] += dt

                    let spinning = rpm > 100
                    if spinning && !wasSpinning { st.spinUps += 1; restFlips.append(clock) }
                    wasSpinning = spinning
                    restFlips.removeAll { clock - $0 > 900 }
                    if restFlips.count >= 4 { note("arrancaYPara4VecesEn15min", 1, "dia \(day) h \(Int(hour)) \(activity) \(decision.reason)"); restFlips = [] }
                    // Cambios de sentido grandes (>800 rpm)
                    if fanDirection >= 0 { if rpm > extremeRPM { extremeRPM = rpm } else if extremeRPM - rpm > 800 { fanDirection = -1; extremeRPM = rpm; st.reversals += 1 } }
                    if fanDirection < 0 { if rpm < extremeRPM { extremeRPM = rpm } else if rpm - extremeRPM > 800 { fanDirection = 1; extremeRPM = rpm; st.reversals += 1 } }

                    if controller.inEmergency && !wasEmergency { st.emergencies += 1 }
                    wasEmergency = controller.inEmergency
                    if case .target(let v) = decision.command, !(v >= fanMin && v <= fanMax) { note("ordenFueraDeRango") }
                    if mode != .system && snapshot != nil && hot >= 101 { if hotSince < 0 { hotSince = clock } } else { hotSince = -1 }
                    if hotSince >= 0 && clock - hotSince >= 6 && rpm < fanMax - 100 { note("calorExtremoSinMaximo", dt, "dia \(day) hot=\(Int(hot)) rpm=\(Int(rpm)) \(decision.reason)") }
                    if decision.reason == .idle && die > 78 { note("sueltaEstandoCaliente", dt, "dia \(day) die=\(Int(die)) hot=\(Int(hot)) \(activity)") }
                    if macAuto && mode != .system && die > 85 { note("mandaMacOSConCalor", dt, "dia \(day) die=\(Int(die)) \(decision.reason)") }
                    if case .target(let v) = decision.command {
                        coldLoud = die < 50 && v > 4000 && !controller.inEmergency ? coldLoud + dt : 0
                        if coldLoud > 60 { note("ventiladorFuerteEnFrio", dt, "dia \(day) die=\(Int(die)) rpm=\(Int(v)) \(decision.reason) \(activity)") }
                        if die > 88 && v < 4000 { note("pocoAireConChipMuyCaliente", dt, "dia \(day) die=\(Int(die)) hot=\(Int(hot)) rpm=\(Int(v)) \(decision.reason) bat=\(Int(battery*100))\(onBattery ? "B" : "") modo=\(mode)") }
                        nightLoud = night && !inCall && v > 5500 && die < 70 ? nightLoud + dt : 0
                        if nightLoud > 60 { note("ruidoDeNocheSinNecesidad", dt, "dia \(day) die=\(Int(die)) rpm=\(Int(v)) \(decision.reason)") }
                    }
                }
                if let e = log.flush(at: Date(timeIntervalSince1970: clock)), e.temp.isNaN { note("registroNaN") }
            }
            if learning {
                if model.isReady { st.readyDays += 1; if st.learnedDay == nil { st.learnedDay = day } }
                else if st.learnedDay != nil { st.modelLostDays += 1 }
            }
            if day % 365 == 364 {
                let n = max(1, yearAcc[4])
                st.yearly.append([yearAcc[0] / n, yearAcc[1] / n, yearAcc[2], yearAcc[3]])
                yearAcc = [0, 0, 0, 0, 0]
            }
        }
        st.modelSamples = model.samples
        for (reason, time) in reasonTime { st.reasons["\(reason)"] = time }
        if learning, let data = try? JSONEncoder().encode(model) {
            st.examples.append("modeloFinal | ready=\(model.isReady) " + String(decoding: data, as: UTF8.self))
        }
        return st
    }
}

@main struct Main {
    static func main() {
        var args: [String: String] = [:]
        let a = Array(CommandLine.arguments.dropFirst())
        for i in stride(from: 0, to: a.count - 1, by: 2) { args[a[i]] = a[i + 1] }
        let days = Int(args["--days"] ?? "1825")!, macs = Int(args["--macs"] ?? "120")!, seed = UInt64(args["--seed"] ?? "2026")!
        let out = args["--out"] ?? "resultados"
        if let one = args["--trace"] {   // --trace <mac> [--arm brisa] [--days N] [--from día]
            var sim = Sim(mac: Mac(id: Int(one)!, seed: seed), arm: args["--arm"] ?? "brisa")
            let from = "d\(args["--from"] ?? "0") "
            var on = false
            sim.trace = { line in if !on && line.hasPrefix(from) { on = true }; if on { print(line) } }
            _ = sim.run(days: days)
            return
        }
        try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        var jobs: [(Int, String)] = []
        for arm in ["brisa", "macos", "sinAprender"] { for i in 0..<macs { jobs.append((i, arm)) } }
        let started = Date()
        DispatchQueue.concurrentPerform(iterations: jobs.count) { j in
            let (id, arm) = jobs[j]
            if FileManager.default.fileExists(atPath: "\(out)/\(arm)-\(id).json") { return }   // se puede reanudar
            var sim = Sim(mac: Mac(id: id, seed: seed), arm: arm)
            let st = sim.run(days: days)
            try! JSONEncoder().encode(st).write(to: URL(fileURLWithPath: "\(out)/\(arm)-\(id).json"), options: .atomic)
        }
        print("hecho en \(Int(Date().timeIntervalSince(started))) s")
    }
}
