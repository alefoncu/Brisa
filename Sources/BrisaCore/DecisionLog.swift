import Foundation

/// Lo que Brisa vio y decidió durante un minuto. Sirve para ajustar sus reglas con datos y no a ojo.
public struct LogEntry: Codable, Sendable, Equatable {
    public var date: Date
    public var temp, hottest, rpm, cpu, gpu, ambient: Double
    public var watts: Double?
    public var asked: Double?    // velocidad pedida; nil si soltó el ventilador todo el minuto
    public var reason: String    // el motivo que más duró
    public var mode: String
    public var active, away, night, call, battery, learned: Bool
}

/// Junta las lecturas de cada segundo en una línea por minuto.
public struct DecisionLog: Sendable {
    private var samples: [(snapshot: Snapshot, context: Context, decision: Decision)] = []
    private var mode = Mode.system
    private var active = false
    private var learned = false
    public var count: Int { samples.count }
    public init() {}

    public mutating func add(_ snapshot: Snapshot, context: Context, decision: Decision,
                             mode: Mode, active: Bool, learned: Bool) {
        samples.append((snapshot, context, decision))
        self.mode = mode; self.active = active; self.learned = learned
    }

    /// nil si no hay al menos 5 segundos que resumir.
    public mutating func flush(at date: Date) -> LogEntry? {
        defer { samples = [] }
        guard samples.count >= 5, let last = samples.last else { return nil }
        func mean(_ values: [Double]) -> Double? {
            values.isEmpty ? nil : (values.reduce(0, +) / Double(values.count) * 10).rounded() / 10
        }
        let asked = samples.compactMap { s -> Double? in
            if case .target(let rpm) = s.decision.command { rpm } else { nil }
        }
        let reasons = Dictionary(grouping: samples, by: { "\($0.decision.reason)" })
        return LogEntry(
            date: date,
            temp: mean(samples.map(\.snapshot.chip)) ?? 0,
            hottest: samples.map(\.snapshot.hottest).max() ?? 0,
            rpm: mean(samples.compactMap(\.snapshot.fan?.rpm)) ?? 0,
            cpu: mean(samples.map { $0.context.cpuLoad * 100 }) ?? 0,
            gpu: mean(samples.map { $0.context.gpuLoad * 100 }) ?? 0,
            ambient: mean(samples.map(\.context.ambient)) ?? 0,
            watts: mean(samples.compactMap(\.snapshot.power)),
            asked: mean(asked),
            reason: reasons.max { $0.value.count < $1.value.count }!.key,
            mode: mode.rawValue, active: active,
            away: last.context.away, night: last.context.isNight, call: last.context.inCall,
            battery: last.context.onBattery, learned: learned)
    }

    public static let maxBytes = 10_000_000   // alrededor de un mes

    /// Añade una línea JSON. Al llenarse, el fichero pasa a «-anterior» y se empieza otro.
    public static func append(_ entry: LogEntry, to url: URL, maxBytes: Int = maxBytes) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        guard var line = try? encoder.encode(entry) else { return }
        line.append(0x0A)
        let files = FileManager.default
        if let size = (try? files.attributesOfItem(atPath: url.path))?[.size] as? Int, size > maxBytes {
            let old = url.deletingPathExtension().path + "-anterior." + url.pathExtension
            try? files.removeItem(atPath: old)
            try? files.moveItem(atPath: url.path, toPath: old)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: url)
        }
    }
}
