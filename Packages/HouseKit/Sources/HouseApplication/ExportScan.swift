import Foundation
import HouseDomain

/// Which set of files one export produces.
public enum ExportKind: String, Sendable, CaseIterable {
    case bundle
    case model3D
    case plan2D
    case data
}

/// The file format that failed, so the caller can name it to the user.
public enum ExportFormat: String, Sendable, CaseIterable {
    case json
    case svg
    case dxf
    case png
    case usdz
    case obj
    case readme
    case source
    case zip

    public var name: String {
        switch self {
        case .json:
            return "JSON"
        case .svg:
            return "SVG"
        case .dxf:
            return "DXF"
        case .png:
            return "PNG"
        case .usdz:
            return "USDZ"
        case .obj:
            return "OBJ"
        case .readme:
            return "README"
        case .source:
            return "the RoomPlan source"
        case .zip:
            return "ZIP"
        }
    }
}

public struct ExportFormatError: Error, Equatable, CustomStringConvertible, LocalizedError {
    public let format: ExportFormat

    public init(_ format: ExportFormat) {
        self.format = format
    }

    public var description: String {
        "\(format.name) could not be written"
    }

    public var errorDescription: String? {
        description
    }
}

/// Builds the files of one export in a fresh directory under its own root. A bundle is all or
/// nothing: when one format fails the directory goes away and the error names the format.
public struct ExportScan: Sendable {
    private let repository: any ScanRepository
    private let root: URL
    private let formatting: any ExportFormatting
    private let rasterizer: any PlanRasterizing
    private let archiver: any Archiving
    private let modelExporter: any ModelExporting

    public init(
        repository: any ScanRepository,
        root: URL,
        formatting: any ExportFormatting,
        rasterizer: any PlanRasterizing,
        archiver: any Archiving,
        modelExporter: any ModelExporting
    ) {
        self.repository = repository
        self.root = root
        self.formatting = formatting
        self.rasterizer = rasterizer
        self.archiver = archiver
        self.modelExporter = modelExporter
    }

    public func execute(_ kind: ExportKind, scanID: UUID) async throws -> URL {
        let record = try await repository.load(id: scanID)
        let house = HouseBuilder.build(
            scene: record.scene,
            overrides: record.overrides,
            info: record.summary
        )
        let plans = house.levels.map(FloorPlanProjector.project)

        let fileManager = FileManager.default
        let work = root.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let folder = work.appending(
            path: Self.folderName(for: record.summary.name),
            directoryHint: .isDirectory
        )

        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            _ = try await write(kind, house: house, plans: plans, record: record, into: folder)
            guard kind == .bundle else { return folder }

            let archive = work.appending(path: folder.lastPathComponent + ".zip")
            do {
                try archiver.zip(directory: folder, to: archive)
            } catch {
                throw ExportFormatError(.zip)
            }
            return archive
        } catch {
            try? fileManager.removeItem(at: work)
            throw error
        }
    }

    private func write(
        _ kind: ExportKind,
        house: House,
        plans: [FloorPlanModel],
        record: ScanRecord,
        into folder: URL
    ) async throws -> [String] {
        switch kind {
        case .data:
            try await writeHouseJSON(house, into: folder)
            let names = ["house.json", "README.md"]
            try await writeReadme(house, files: names, into: folder)
            return names
        case .plan2D:
            return try await writePlans(plans, into: folder)
        case .model3D:
            try await writeModel(record: record, house: house, into: folder)
            return ["model.usdz", "model.obj"]
        case .bundle:
            try await writeHouseJSON(house, into: folder)
            var names = ["house.json"]
            names += try await writePlans(plans, into: folder)
            try await writeModel(record: record, house: house, into: folder)
            names += ["model.usdz", "model.obj"]
            names.append("README.md")
            names += try await writeSource(record, into: folder)
            try await writeReadme(house, files: names, into: folder)
            return names
        }
    }

    private func writeHouseJSON(_ house: House, into folder: URL) async throws {
        try await step(.json) {
            try write(formatting.houseJSON(house), named: "house.json", in: folder)
        }
    }

    private func writeReadme(_ house: House, files: [String], into folder: URL) async throws {
        try await step(.readme) {
            try writeText(formatting.readme(house, files: files), named: "README.md", in: folder)
        }
    }

    private func writeModel(record: ScanRecord, house: House, into folder: URL) async throws {
        let destination = folder.appending(path: "model.usdz")
        try await step(.usdz) {
            try await modelExporter.usdz(for: record, to: destination)
        }
        try await step(.obj) {
            try writeText(formatting.modelOBJ(house), named: "model.obj", in: folder)
        }
    }

    private func writePlans(_ plans: [FloorPlanModel], into folder: URL) async throws -> [String] {
        guard !plans.isEmpty else { return [] }

        let svgNames = Self.fileNames(for: plans, kind: "svg")
        for (plan, name) in zip(plans, svgNames) {
            try await step(.svg) {
                try writeText(formatting.planSVG(plan), named: name, in: folder)
            }
        }
        let dxfNames = Self.fileNames(for: plans, kind: "dxf")
        for (plan, name) in zip(plans, dxfNames) {
            try await step(.dxf) {
                try writeText(formatting.planDXF(plan), named: name, in: folder)
            }
        }
        let pngNames = Self.fileNames(for: plans, kind: "png")
        for (plan, name) in zip(plans, pngNames) {
            try await step(.png) {
                try write(rasterizer.png(for: plan), named: name, in: folder)
            }
        }
        return svgNames + dxfNames + pngNames
    }

    private func writeSource(_ record: ScanRecord, into folder: URL) async throws -> [String] {
        let directory = folder.appending(path: "source", directoryHint: .isDirectory)
        let captures: [(name: String, data: Data)]
        if let structure = record.structure {
            captures = [("roomplan.json", structure.raw.data)]
        } else {
            captures = record.rooms.enumerated().map {
                ("roomplan-room-\($0.offset).json", $0.element.raw.data)
            }
        }

        try await step(.source) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for capture in captures {
                try write(capture.data, named: capture.name, in: directory)
            }
        }
        return captures.map { "source/" + $0.name }
    }

    private func step(_ format: ExportFormat, _ body: () async throws -> Void) async throws {
        do {
            try await body()
        } catch let error as ExportFormatError {
            throw error
        } catch {
            throw ExportFormatError(format)
        }
    }

    private func write(_ data: Data, named name: String, in directory: URL) throws {
        try data.write(to: directory.appending(path: name), options: .atomic)
    }

    private func writeText(_ text: String, named name: String, in directory: URL) throws {
        try write(Data(text.utf8), named: name, in: directory)
    }

    private static func fileNames(for plans: [FloorPlanModel], kind: String) -> [String] {
        plans.count == 1 ? ["plan.\(kind)"] : plans.map { "plan-level-\($0.index).\(kind)" }
    }

    /// The scan name as a directory name: no path separators, no hidden leading dot, never empty.
    static func folderName(for name: String) -> String {
        let forbidden: Set<Character> = ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]
        var cleaned = String(
            name.map { character in
                forbidden.contains(character) || character.isNewline || character == "\0"
                    ? "-"
                    : character
            }
        )
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") {
            cleaned.removeFirst()
        }
        cleaned = String(cleaned.prefix(maximumFolderNameLength))
        cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "scan" : cleaned
    }

    private static let maximumFolderNameLength = 80
}

