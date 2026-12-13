import Foundation
import HouseApplication
import HouseDomain

/// Stores each scan as a directory of files under the root it is given. The files under the
/// captures directory hold the raw bytes of every capture and are the only source of geometry;
/// a scene is rebuilt through the decoder each time a record is loaded.
///
/// Foundation only, so the tests for this type run on macOS.
public struct FileScanRepository: ScanRepository {
    public let root: URL

    private let decodeScene: @Sendable (RawCapture) throws -> ScannedScene
    private let beforeWrite: @Sendable (URL) throws -> Void

    public init(
        root: URL,
        decodeScene: @escaping @Sendable (RawCapture) throws -> ScannedScene,
        beforeWrite: @escaping @Sendable (URL) throws -> Void = { _ in }
    ) {
        self.root = root
        self.decodeScene = decodeScene
        self.beforeWrite = beforeWrite
    }

    public func list() async throws -> [ScanSummary] {
        try scanRoot().readable
    }

    public func unreadableScanIDs() async throws -> [UUID] {
        try scanRoot().unreadable
    }

    public func save(_ record: ScanRecord) async throws {
        let fileManager = FileManager()
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)

        let staging = root.appending(
            path: stagingPrefix + UUID().uuidString,
            directoryHint: .isDirectory
        )
        do {
            try write(record, into: staging)
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }

        let target = directory(for: record.summary.id)
        guard fileManager.fileExists(atPath: target.path(percentEncoded: false)) else {
            try fileManager.moveItem(at: staging, to: target)
            return
        }

        let replaced = root.appending(
            path: replacedPrefix + UUID().uuidString,
            directoryHint: .isDirectory
        )
        try fileManager.moveItem(at: target, to: replaced)
        do {
            try fileManager.moveItem(at: staging, to: target)
        } catch {
            try? fileManager.moveItem(at: replaced, to: target)
            try? fileManager.removeItem(at: staging)
            throw error
        }
        try? fileManager.removeItem(at: replaced)
    }

    public func load(id: UUID) async throws -> ScanRecord {
        let scanDirectory = directory(for: id)
        guard FileManager().fileExists(atPath: scanDirectory.path(percentEncoded: false)) else {
            throw ScanRepositoryError.notFound(id)
        }
        guard let manifest = readManifest(in: scanDirectory), manifest.id == id else {
            throw ScanRepositoryError.corrupt(id)
        }

        let overrides: [DoorOverride]
        do {
            overrides = try decode(ScanOverrideFile.self, from: url(in: scanDirectory, named: recordName))
                .overrides()
        } catch {
            throw ScanRepositoryError.corrupt(id)
        }

        var rooms: [RoomCapture] = []
        var structure: StructureCapture?
        for capture in manifest.captures {
            let raw = RawCapture(
                id: capture.id,
                kind: capture.kind.rawKind,
                data: try captureData(capture, in: scanDirectory, scanID: id)
            )

            let scene: ScannedScene
            do {
                scene = try decodeScene(raw)
            } catch {
                throw ScanRepositoryError.corrupt(id)
            }

            switch capture.kind {
            case .room:
                rooms.append(RoomCapture(id: capture.id, scene: scene, raw: raw))
            case .structure:
                guard structure == nil else {
                    throw ScanRepositoryError.corrupt(id)
                }
                structure = StructureCapture(id: capture.id, scene: scene, raw: raw)
            }
        }

        return ScanRecord(
            summary: manifest.summary,
            rooms: rooms,
            structure: structure,
            overrides: overrides
        )
    }

    public func delete(id: UUID) async throws {
        let fileManager = FileManager()
        let scanDirectory = directory(for: id)
        guard fileManager.fileExists(atPath: scanDirectory.path(percentEncoded: false)) else {
            return
        }
        try fileManager.removeItem(at: scanDirectory)
    }

    private func scanRoot() throws -> (readable: [ScanSummary], unreadable: [UUID]) {
        let fileManager = FileManager()
        guard fileManager.fileExists(atPath: root.path(percentEncoded: false)) else {
            return ([], [])
        }

        let entries = try fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        var readable: [ScanSummary] = []
        var unreadable: [UUID] = []
        for entry in entries where isDirectory(entry) {
            guard let id = UUID(uuidString: entry.lastPathComponent) else {
                continue
            }
            guard let manifest = readManifest(in: entry), manifest.id == id else {
                unreadable.append(id)
                continue
            }
            readable.append(manifest.summary)
        }

        readable.sort { first, second in
            if first.createdAt != second.createdAt {
                return first.createdAt > second.createdAt
            }
            return first.id.uuidString > second.id.uuidString
        }
        return (readable, unreadable.sorted { $0.uuidString < $1.uuidString })
    }

    private func write(_ record: ScanRecord, into directory: URL) throws {
        let capturesDirectory = directory.appending(
            path: capturesDirectoryName,
            directoryHint: .isDirectory
        )
        try FileManager().createDirectory(at: capturesDirectory, withIntermediateDirectories: true)

        var captures: [ScanManifest.Capture] = []
        for room in record.rooms {
            try writeFile(room.raw.data, to: captureURL(for: room.id, in: directory))
            captures.append(ScanManifest.Capture(id: room.id, kind: .room))
        }
        if let structure = record.structure {
            try writeFile(structure.raw.data, to: captureURL(for: structure.id, in: directory))
            captures.append(ScanManifest.Capture(id: structure.id, kind: .structure))
        }

        try encode(ScanOverrideFile(overrides: record.overrides), to: url(in: directory, named: recordName))
        try encode(
            ScanManifest(summary: record.summary, captures: captures),
            to: url(in: directory, named: manifestName)
        )
    }

    private func captureData(
        _ capture: ScanManifest.Capture,
        in scanDirectory: URL,
        scanID: UUID
    ) throws -> Data {
        do {
            return try Data(contentsOf: captureURL(for: capture.id, in: scanDirectory))
        } catch {
            throw ScanRepositoryError.corrupt(scanID)
        }
    }

    private func readManifest(in scanDirectory: URL) -> ScanManifest? {
        guard let manifest = try? decode(
            ScanManifest.self,
            from: url(in: scanDirectory, named: manifestName)
        ) else {
            return nil
        }
        guard manifest.schemaVersion == ScanManifest.currentSchemaVersion else {
            return nil
        }
        return manifest
    }

    private func decode<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(type, from: data)
    }

    private func encode<T: Encodable>(_ value: T, to url: URL) throws {
        try writeFile(try JSONEncoder().encode(value), to: url)
    }

    private func writeFile(_ data: Data, to url: URL) throws {
        try beforeWrite(url)
        try data.write(to: url, options: .atomic)
    }

    private func captureURL(for captureID: UUID, in scanDirectory: URL) -> URL {
        url(in: scanDirectory, named: capturesDirectoryName)
            .appending(path: captureID.uuidString + ".json")
    }

    private func url(in scanDirectory: URL, named name: String) -> URL {
        scanDirectory.appending(path: name)
    }

    private func directory(for id: UUID) -> URL {
        root.appending(path: id.uuidString, directoryHint: .isDirectory)
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    private let manifestName = "manifest.json"
    private let recordName = "record.json"
    private let capturesDirectoryName = "roomplan"
    private let stagingPrefix = ".staging-"
    private let replacedPrefix = ".replaced-"
}
