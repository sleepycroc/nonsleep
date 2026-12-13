import Foundation

public enum ConfigStoreError: Error, Equatable {
    case corrupted(String)
    case unsupportedSchemaVersion(Int)
}

public struct ConfigStore: Sendable {
    public let url: URL

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NonSleep", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    public init(url: URL = ConfigStore.defaultURL) {
        self.url = url
    }

    public func load() throws -> NonSleepConfig {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return NonSleepConfig()
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .deferredToDate
        do {
            let version = try decoder.decode(SchemaVersionProbe.self, from: data).schemaVersion
            guard version <= NonSleepConfig.currentSchemaVersion else {
                throw ConfigStoreError.unsupportedSchemaVersion(version)
            }
            return try decoder.decode(NonSleepConfig.self, from: data)
        } catch let error as DecodingError {
            throw ConfigStoreError.corrupted(String(describing: error))
        }
    }

    public func save(_ config: NonSleepConfig) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .deferredToDate
        let data = try encoder.encode(config)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: url, options: .atomic)
    }
}

private struct SchemaVersionProbe: Decodable {
    let schemaVersion: Int
}
