import BrisaCore
import CSMC
import CSMCWrite
import Foundation

/// El SMC real. Solo se usa desde la cola del servicio.
final class MacFan: FanHardware {
    private let sensors = SensorReader()
    private let marker = "/var/run/\(helperServiceName).forced"

    private func value(_ key: String) -> Double? {
        var v = 0.0
        return smc_read(key, &v) ? v : nil
    }
    func limits() -> (min: Double, max: Double)? {
        guard let low = value("F0Mn"), let high = value("F0Mx") else { return nil }
        return (low, high)
    }
    func hottest() -> Double? { sensors?.read()?.cpuHottest }
    func target() -> Double? { value("F0Tg") }
    func isForced() -> Bool? { value("F0Md").map { $0 == 1 } }
    func force(rpm: Double) -> Bool { smc_fan_force(Float(rpm)) }
    func release() -> Bool { smc_fan_auto() }
    var forcedMarker: Bool {
        get { FileManager.default.fileExists(atPath: marker) }
        set {
            if newValue { FileManager.default.createFile(atPath: marker, contents: nil) }
            else { try? FileManager.default.removeItem(atPath: marker) }
        }
    }
}

/// Todo el estado vive en `queue`.
final class Service: NSObject, NSXPCListenerDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: helperServiceName)
    private var fanGuard = FanGuard(hardware: MacFan())
    private var owner: ObjectIdentifier?

    private var now: Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1e9 }   // cuenta también el reposo

    func recover() { queue.sync { fanGuard.recover() } }

    /// Temporizador y señales. Van aquí y no en el nivel superior de main.swift: allí los bloques
    /// quedan ligados al hilo principal y Swift aborta el proceso al ejecutarlos en `queue`.
    func schedule() -> [any DispatchSourceProtocol] {
        // Al pararlo (desinstalar, apagar) devuelve el mando antes de salir.
        var sources: [any DispatchSourceProtocol] = [SIGTERM, SIGINT, SIGHUP].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: queue)
            source.setEventHandler { [self] in releaseAll(); exit(0) }
            return source
        }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [self] in tick() }
        sources.append(timer)
        let watch = DispatchSource.makeTimerSource(queue: queue)
        watch.schedule(deadline: .now() + 1, repeating: .milliseconds(50), leeway: .milliseconds(5))
        watch.setEventHandler { [self] in _ = fanGuard.reassert(now: now) }
        sources.append(watch)
        sources.forEach { $0.resume() }
        return sources
    }
    func tick() {
        fanGuard.tick(now: now)
        if !fanGuard.isControlling { owner = nil }
    }
    func releaseAll() { fanGuard.release(); owner = nil }

    func setFan(_ rpm: Double, from client: ObjectIdentifier) -> GuardStatus {
        if !fanGuard.isControlling { owner = nil }
        if let owner, owner != client { return .otherController }
        let result = fanGuard.request(rpm: rpm, now: now)
        owner = fanGuard.isControlling ? client : nil
        return result
    }
    /// Solo suelta quien manda: así nunca se pisa a otro programa.
    func release(from client: ObjectIdentifier) {
        if owner == client { releaseAll() }
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let session = Session(service: self)
        let id = ObjectIdentifier(session)
        connection.exportedInterface = NSXPCInterface(with: BrisaHelperProtocol.self)
        connection.exportedObject = session
        connection.invalidationHandler = { [self] in queue.async { self.release(from: id) } }
        connection.resume()
        return true
    }
}

final class Session: NSObject, BrisaHelperProtocol, @unchecked Sendable {
    let service: Service
    init(service: Service) { self.service = service }

    func setFan(rpm: Double, reply: @escaping @Sendable (Int) -> Void) {
        let id = ObjectIdentifier(self)
        service.queue.async { [service] in reply(service.setFan(rpm, from: id).rawValue) }
    }
    func releaseFan(reply: @escaping @Sendable (Int) -> Void) {
        let id = ObjectIdentifier(self)
        service.queue.async { [service] in
            service.release(from: id)
            reply(GuardStatus.ok.rawValue)
        }
    }
}

let service = Service()
service.recover()

guard smc_open(), let requirement = peerRequirement(identifier: appIdentifier) else {
    FileHandle.standardError.write(Data("Brisa: sin acceso al SMC o sin firma válida\n".utf8))
    exit(1)
}

let schedules = service.schedule()

let listener = NSXPCListener(machServiceName: helperServiceName)
listener.setConnectionCodeSigningRequirement(requirement)
listener.delegate = service
listener.resume()
dispatchMain()
