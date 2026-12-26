import CoreAudio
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
    /// ¿Hay alguna app usando el micrófono? No abre el micro ni pide permiso.
    public static func microphoneInUse() -> Bool {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr else { return false }
        address.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        var running: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr else { return false }
        return running != 0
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

    public static func isNight(_ date: Date = Date()) -> Bool {
        let hour = Calendar.current.component(.hour, from: date)
        return hour >= 23 || hour < 8
    }
}

public struct ProcessUsage: Sendable, Identifiable, Equatable {
    public var name: String
    public var cpu: Double   // % de un núcleo
    public var id: String { name }

    public static func top(_ limit: Int = 3) -> [ProcessUsage] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-Aceo", "pcpu=,comm=", "-r"]
        task.environment = ["LC_ALL": "C"]
        let pipe = Pipe()
        task.standardOutput = pipe
        guard (try? task.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return parse(String(decoding: data, as: UTF8.self), limit: limit)
    }

    /// Suma los procesos con el mismo nombre y descarta el propio `ps`.
    static func parse(_ output: String, limit: Int) -> [ProcessUsage] {
        var total: [String: Double] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2, let cpu = Double(parts[0]) else { continue }
            let name = parts[1].trimmingCharacters(in: .whitespaces)
            if name != "ps" { total[name, default: 0] += cpu }
        }
        return total.map { ProcessUsage(name: $0.key, cpu: $0.value) }
            .filter { $0.cpu >= 1 }
            .sorted { $0.cpu > $1.cpu }
            .prefix(limit).map { $0 }
    }
}
