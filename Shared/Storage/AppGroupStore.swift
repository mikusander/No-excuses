import Foundation

/// Store JSON atomico condiviso tra app principale e Widget Extension via App Group.
/// Esegue fallback automatico su ApplicationSupportDirectory se il container App Group non è disponibile.
enum AppGroupStore {
    static let appGroupIdentifier = "group.com.noexcuses.workout"

    private static var baseDirectory: URL {
        let fm = FileManager.default
        #if SWIFT_PACKAGE && os(macOS)
            // Il pacchetto di test non dispone degli entitlement dell'app.
            return fm.temporaryDirectory
        #else
            if let container = fm.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
                let dir = container.appendingPathComponent("NoExcusesStore", isDirectory: true)
                try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
                return dir
            }
            let appSupport =
                fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fm.temporaryDirectory
            let dir = appSupport.appendingPathComponent("NoExcusesStore", isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        #endif
    }

    static func fileURL(for fileName: String) -> URL {
        baseDirectory.appendingPathComponent(fileName)
    }

    /// Le code devono distinguere un file assente da un file non leggibile.
    static func read<T: Decodable>(_ type: T.Type, fileName: String) throws -> T? {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL(for: fileName))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: data)
    }

    static func load<T: Decodable>(_ type: T.Type, fileName: String) -> T? {
        try? read(type, fileName: fileName)
    }

    static func write<T: Encodable>(_ value: T, fileName: String) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        try data.write(to: fileURL(for: fileName), options: .atomic)
    }

    @discardableResult
    static func save<T: Encodable>(_ value: T, fileName: String) -> Bool {
        do {
            try write(value, fileName: fileName)
            return true
        } catch {
            #if DEBUG
                print("[AppGroupStore] Errore scrittura \(fileName): \(error)")
            #endif
            return false
        }
    }

    static func delete(fileName: String) {
        let url = fileURL(for: fileName)
        try? FileManager.default.removeItem(at: url)
    }
}
