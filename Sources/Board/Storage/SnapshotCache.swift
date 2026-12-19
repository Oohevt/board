import Foundation

actor SnapshotCache {
    static let shared = SnapshotCache()

    private let fileURL: URL
    private var memory: [ProviderID: ProviderCardSnapshot] = [:]
    private var loaded = false

    private var diagnostics: [ProviderID: ProviderCardSnapshot] = [:]

    init(directory: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = directory ?? base.appendingPathComponent("Board", isDirectory: true)
        self.fileURL = dir.appendingPathComponent("snapshots.json", isDirectory: false)
    }

    func remove(_ ids: Set<ProviderID>) {
        ensureLoaded()
        for id in ids { memory[id] = nil }
        persist()
    }

    func loadAll() -> [ProviderID: ProviderCardSnapshot] {
        ensureLoaded()
        return memory.mapValues { $0.cachedCopy(reason: "缓存") }
    }

    func saveBatch(_ snapshots: [ProviderCardSnapshot]) {
        guard !snapshots.isEmpty else { return }
        ensureLoaded()
        var changed = false
        for snapshot in snapshots {
            let id = snapshot.providerID
            let copy = snapshot.cachedCopy(reason: "缓存")
            if let previous = memory[id], previous.sameContent(as: copy),
               abs(copy.fetchedAt.timeIntervalSince(previous.fetchedAt)) < 900 { continue }
            memory[id] = copy
            changed = true
        }
        if changed { persist() }
    }

    func saveDiagnostics(_ snapshots: [ProviderID: ProviderCardSnapshot]) {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if diagnostics.count == snapshots.count, snapshots.allSatisfy({ id, current in
            guard let old = diagnostics[id] else { return false }
            return old.sameContent(as: current) && abs(current.fetchedAt.timeIntervalSince(old.fetchedAt)) < 900
        }) { return }
        let diagURL = dir.appendingPathComponent("diagnostics.json", isDirectory: false)
        var raw: [String: ProviderCardSnapshot] = [:]
        for (k, v) in snapshots {
            raw[k.rawValue] = v
            raw[k.rawValue]?.apiSpend = nil
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(raw) {
            if (try? data.write(to: diagURL, options: .atomic)) != nil { diagnostics = snapshots }
        }
    }

    private func ensureLoaded() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([String: ProviderCardSnapshot].self, from: data) {
            var map: [ProviderID: ProviderCardSnapshot] = [:]
            for (k, v) in decoded {
                if let id = ProviderID(rawValue: k) {
                    map[id] = v
                }
            }
            memory = map
        }
    }

    private func persist() {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var raw: [String: ProviderCardSnapshot] = [:]
        for (k, v) in memory {
            raw[k.rawValue] = v
            raw[k.rawValue]?.apiSpend = nil
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(raw) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

private extension ProviderCardSnapshot {
    func sameContent(as other: Self) -> Bool {
        rows == other.rows && health == other.health && planTier == other.planTier &&
        sourceLabel == other.sourceLabel && extraMetrics == other.extraMetrics && accountScope == other.accountScope
    }
}
