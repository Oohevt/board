import Foundation

actor SnapshotCache {
    static let shared = SnapshotCache()

    private let fileURL: URL
    private var memory: [ProviderID: ProviderCardSnapshot] = [:]
    private var loaded = false

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Board", isDirectory: true)
        self.fileURL = dir.appendingPathComponent("snapshots.json", isDirectory: false)
    }

    func loadAll() -> [ProviderID: ProviderCardSnapshot] {
        ensureLoaded()
        return memory
    }

    func snapshot(for id: ProviderID) -> ProviderCardSnapshot? {
        ensureLoaded()
        return memory[id]
    }

    func save(_ snapshot: ProviderCardSnapshot) {
        ensureLoaded()
        memory[snapshot.providerID] = snapshot
        persist()
    }

    func saveDiagnostics(_ snapshots: [ProviderID: ProviderCardSnapshot]) {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let diagURL = dir.appendingPathComponent("diagnostics.json", isDirectory: false)
        var raw: [String: ProviderCardSnapshot] = [:]
        for (k, v) in snapshots {
            raw[k.rawValue] = v
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(raw) {
            try? data.write(to: diagURL, options: .atomic)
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
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(raw) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
