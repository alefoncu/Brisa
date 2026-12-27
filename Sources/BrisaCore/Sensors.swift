import CSMC
import Foundation

public struct FanReading: Sendable, Equatable {
    public var rpm: Double
    public var minRPM: Double
    public var maxRPM: Double
    public init(rpm: Double, minRPM: Double, maxRPM: Double) {
        self.rpm = rpm; self.minRPM = minRPM; self.maxRPM = maxRPM
    }
}

public struct Snapshot: Sendable, Equatable {
    public var cpuAverage: Double
    public var cpuHottest: Double
    public var gpu: Double?
    public var battery: Double?
    public var gpuHottest: Double?
    public var fan: FanReading?
    public var power: Double?   // vatios que gasta el Mac entero
    public var skin: Double?    // el sensor de carcasa más fresco
    public init(cpuAverage: Double, cpuHottest: Double, gpu: Double? = nil, gpuHottest: Double? = nil,
                battery: Double? = nil, fan: FanReading? = nil, power: Double? = nil, skin: Double? = nil) {
        self.cpuAverage = cpuAverage; self.cpuHottest = cpuHottest; self.gpu = gpu
        self.gpuHottest = gpuHottest; self.battery = battery; self.fan = fan; self.power = power; self.skin = skin
    }
    /// El punto más caliente del chip, sea del procesador o de la gráfica.
    public var hottest: Double { max(cpuHottest, gpuHottest ?? 0) }
    /// La temperatura media que guía al ventilador: la de la pieza del chip que más apriete.
    public var chip: Double { max(cpuAverage, gpu ?? 0) }
}

/// Sensores de un mismo componente.
public struct SensorGroup: Sendable, Identifiable, Equatable {
    /// Solo las familias de claves que se sabe a qué pieza corresponden.
    public enum Part: String, Sendable, CaseIterable {
        case cpu, gpu, ssd, charger, wifi, battery
        var prefixes: [String] {
            switch self {
            case .cpu: ["Tp", "Te"]
            case .gpu: ["Tg"]
            case .ssd: ["TH0"]
            case .charger: ["TCHP"]
            case .wifi: ["TW0"]
            case .battery: ["TB"]
            }
        }
    }
    public struct Sensor: Sendable, Identifiable, Equatable {
        public var id: String
        public var temp: Double
    }
    public var part: Part
    public var sensors: [Sensor]
    public var id: Part { part }
    public var average: Double { sensors.reduce(0) { $0 + $1.temp } / Double(sensors.count) }
    public var hottest: Double { sensors.map(\.temp).max() ?? 0 }

    public static func part(of key: String) -> Part? {
        Part.allCases.first { $0.prefixes.contains { key.hasPrefix($0) } }
    }

    /// Agrupa las lecturas por pieza, sin las que no tengan ningún valor creíble.
    public static func group(_ readings: [String: Double]) -> [SensorGroup] {
        Part.allCases.compactMap { part in
            let sensors = readings.filter { self.part(of: $0.key) == part && $0.value > 15 && $0.value < 130 }
                .map { Sensor(id: $0.key, temp: $0.value) }
                .sorted { $0.id < $1.id }
            return sensors.isEmpty ? nil : SensorGroup(part: part, sensors: sensors)
        }
    }
}

/// Lee temperaturas y ventilador. Solo lectura. Las claves Tp*/Tg* son las de Apple Silicon.
public final class SensorReader {
    private var cpuKeys: [String] = []
    private var gpuKeys: [String] = []
    private var partKeys: [String] = []

    public init?() {
        guard smc_open() else { return nil }
        var name = [CChar](repeating: 0, count: 5)
        for index in 0..<smc_key_count() where smc_key_at(index, &name) {
            let key = String(decoding: name.prefix(4).map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if SensorGroup.part(of: key) == .cpu { cpuKeys.append(key) }
            if key.hasPrefix("Tg") { gpuKeys.append(key) }
            if SensorGroup.part(of: key) != nil { partKeys.append(key) }
        }
    }

    private func value(_ key: String) -> Double? {
        var v = 0.0
        return smc_read(key, &v) ? v : nil
    }

    private func temperatures(_ keys: [String]) -> [Double] {
        keys.compactMap(value).filter { $0 > 15 && $0 < 130 }
    }

    /// Todos los sensores de pieza conocida. Son muchas lecturas: solo para cuando se están mirando.
    public func parts() -> [SensorGroup] {
        SensorGroup.group(Dictionary(partKeys.compactMap { key in value(key).map { (key, $0) } }, uniquingKeysWith: { a, _ in a }))
    }

    /// nil si no hay ninguna temperatura de CPU válida: sin datos no se decide nada.
    public func read() -> Snapshot? {
        let cpu = temperatures(cpuKeys)
        guard let hottest = cpu.max() else { return nil }
        let gpu = temperatures(gpuKeys)
        var fan: FanReading?
        if let rpm = value("F0Ac"), let low = value("F0Mn"), let high = value("F0Mx"), high > low {
            fan = FanReading(rpm: rpm, minRPM: low, maxRPM: high)
        }
        return Snapshot(
            cpuAverage: cpu.reduce(0, +) / Double(cpu.count),
            cpuHottest: hottest,
            gpu: gpu.isEmpty ? nil : gpu.reduce(0, +) / Double(gpu.count),
            gpuHottest: gpu.max(),
            battery: value("TB0T"),
            fan: fan,
            power: value("PSTR").flatMap { $0 > 0 && $0 < 250 ? $0 : nil },
            skin: ["Ts1P", "TsOP"].compactMap(value).filter { $0 > 5 && $0 < 60 }.min()
        )
    }
}
