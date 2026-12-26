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
    public init(cpuAverage: Double, cpuHottest: Double, gpu: Double? = nil, gpuHottest: Double? = nil,
                battery: Double? = nil, fan: FanReading? = nil) {
        self.cpuAverage = cpuAverage; self.cpuHottest = cpuHottest; self.gpu = gpu
        self.gpuHottest = gpuHottest; self.battery = battery; self.fan = fan
    }
    /// El punto más caliente del chip, sea del procesador o de la gráfica.
    public var hottest: Double { max(cpuHottest, gpuHottest ?? 0) }
}

/// Lee temperaturas y ventilador. Solo lectura. Las claves Tp*/Tg* son las de Apple Silicon.
public final class SensorReader {
    private var cpuKeys: [String] = []
    private var gpuKeys: [String] = []

    public init?() {
        guard smc_open() else { return nil }
        var name = [CChar](repeating: 0, count: 5)
        for index in 0..<smc_key_count() where smc_key_at(index, &name) {
            let key = String(decoding: name.prefix(4).map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if key.hasPrefix("Tp") { cpuKeys.append(key) }
            if key.hasPrefix("Tg") { gpuKeys.append(key) }
        }
    }

    private func value(_ key: String) -> Double? {
        var v = 0.0
        return smc_read(key, &v) ? v : nil
    }

    private func temperatures(_ keys: [String]) -> [Double] {
        keys.compactMap(value).filter { $0 > 15 && $0 < 130 }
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
            fan: fan
        )
    }
}
