import Foundation

/// Store JSON atomico condiviso tra app principale e Widget Extension via App Group.
/// Esegue fallback automatico su ApplicationSupportDirectory se il container App Group non è disponibile.
enum AppGroupStore {
    static let appGroupIdentifier = "group.com.noexcuses.workout"

    private static var baseDirectory: URL {
        let fm = FileManager.default
        if let container = fm.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            let dir = container.appendingPathComponent("NoExcusesStore", isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        }
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let dir = appSupport.appendingPathComponent("NoExcusesStore", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func fileURL(for fileName: String) -> URL {
        baseDirectory.appendingPathComponent(fileName)
    }

    static func load<T: Decodable>(_ type: T.Type, fileName: String) -> T? {
        let url = fileURL(for: fileName)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(T.self, from: data)
        } catch {
            return nil
        }
    }

    static func save<T: Encodable>(_ value: T, fileName: String) {
        let url = fileURL(for: fileName)
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(value)
            try data.write(to: url, options: [.atomic])
        } catch {
            #if DEBUG
            print("[AppGroupStore] Errore scrittura \(fileName): \(error)")
            #endif
        }
    }

    static func delete(fileName: String) {
        let url = fileURL(for: fileName)
        try? FileManager.default.removeItem(at: url)
    }
}
