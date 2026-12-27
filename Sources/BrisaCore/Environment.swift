import CoreAudio
import CoreGraphics
import Darwin
import Foundation
import IOKit
import IOKit.ps

/// Carga total de CPU entre dos lecturas.
public struct LoadMeter {
    private var previous: (busy: UInt64, total: UInt64)?
    public init() {}
    public mutating func read() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let (user, system, idle, nice) = info.cpu_ticks
        let busy = UInt64(user) + UInt64(system) + UInt64(nice)
        let total = busy + UInt64(idle)
        defer { previous = (busy, total) }
        guard let p = previous, total > p.total, busy >= p.busy else { return 0 }
        return Double(busy - p.busy) / Double(total - p.total)
    }
}

public enum SystemState {
    /// Segundos desde el arranque **contando el reposo**: así un despertar se ve como un hueco y
    /// se olvida lo de antes. `systemUptime` se para con el Mac dormido y no sirve.
    public static func monotonicNow() -> Double {
        Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1e9
    }

    /// ¿Hay alguna app usando un micrófono, sea el que sea? No abre el micro ni pide permiso.
    public static func microphoneInUse() -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return false }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &devices) == noErr else { return false }
        return devices.contains { device in
            var input = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioObjectPropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain)
            var streams = UInt32(0)
            guard AudioObjectGetPropertyDataSize(device, &input, 0, nil, &streams) == noErr, streams > 0 else { return false }
            // En el ámbito de entrada: unos auriculares solo sonando música no son una llamada.
            var running = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain)
            var on: UInt32 = 0
            var length = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(device, &running, 0, nil, &length, &on) == noErr && on != 0
        }
    }

    public static func isCharging() -> Bool {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        return list.contains {
            let d = IOPSGetPowerSourceDescription(blob, $0)?.takeUnretainedValue() as? [String: Any]
            return d?[kIOPSIsChargingKey] as? Bool ?? false
        }
    }

    /// Si el Mac tira de batería y cuánta queda (0…1).
    public static func battery() -> (onBattery: Bool, level: Double) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return (false, 1) }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  let now = d[kIOPSCurrentCapacityKey] as? Int,
                  let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return (d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue, Double(now) / Double(max))
        }
        return (false, 1)
    }

    /// Uso de la gráfica (0…1); 0 si no se puede saber.
    public static func gpuLoad() -> Double {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return 0 }
        defer { IOObjectRelease(iterator) }
        var highest = 0.0
        while case let service = IOIteratorNext(iterator), service != 0 {
            let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any]
            if let percent = stats?["Device Utilization %"] as? Int { highest = max(highest, Double(percent) / 100) }
            IOObjectRelease(service)
        }
        return highest
    }

    /// Pantalla bloqueada o apagada. No basta con no tocar nada: se puede estar viendo un vídeo.
    public static func isAway() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool == true || CGDisplayIsAsleep(CGMainDisplayID()) != 0
    }

    /// Segundos sin tocar teclado ni ratón. No necesita permisos: no dice qué se ha pulsado.
    public static func idleSeconds() -> Double {
        guard let any = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
    }

    public static func isNight(_ date: Date = Date()) -> Bool {
        let hour = Calendar.current.component(.hour, from: date)
        return hour >= 23 || hour < 8
    }
}

public struct ProcessUsage: Sendable, Identifiable, Equatable {
    public var name: String
    public var cpu: Double   // % de un núcleo
    /// Procesos que se han sumado.
    public var count = 1
    /// Ruta del `.app` al que pertenecen, si son de una app.
    public var appPath: String?
    /// Parte del sistema: no es algo que el usuario pueda o deba cerrar.
    public var isSystem = false
    public var id: String { name }

    public static func top(_ limit: Int = 3) -> [ProcessUsage] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-Aeo", "pcpu=,comm=", "-r"]
        task.environment = ["LC_ALL": "en_US.UTF-8"]
        let pipe = Pipe()
        task.standardOutput = pipe
        guard (try? task.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return parse(String(decoding: data, as: UTF8.self), limit: limit)
    }

    /// Suma los procesos de la misma app (ayudantes incluidos) o con el mismo nombre, y descarta el propio `ps`.
    static func parse(_ output: String, limit: Int) -> [ProcessUsage] {
        var total: [String: ProcessUsage] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            // Con coma decimal si el sistema está en español.
            guard parts.count == 2, let cpu = Double(parts[0].replacingOccurrences(of: ",", with: ".")) else { continue }
            let command = parts[1].trimmingCharacters(in: .whitespaces)
            let path = command.split(separator: "/").map(String.init)
            var name = command.hasPrefix("/") ? path.last ?? command : command
            var appPath: String?
            if command.hasPrefix("/"), let i = path.firstIndex(where: { $0.hasSuffix(".app") }) {
                name = String(path[i].dropLast(4))
                appPath = "/" + path[...i].joined(separator: "/")
            }
            if name == "ps" { continue }
            if var p = total[name] {
                p.cpu += cpu
                p.count += 1
                total[name] = p
            } else {
                let system = ["/usr/libexec/", "/usr/sbin/", "/System/Library/"].contains { command.hasPrefix($0) }
                total[name] = ProcessUsage(name: name, cpu: cpu, appPath: appPath, isSystem: system)
            }
        }
        return total.values
            .filter { $0.cpu >= 1 }
            .sorted { $0.cpu > $1.cpu }
            .prefix(limit).map { $0 }
    }
}
