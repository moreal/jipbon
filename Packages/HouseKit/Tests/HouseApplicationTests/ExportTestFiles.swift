import Foundation
import HouseApplication
import HouseDomain

enum StubExportError: Error, Equatable {
    case port
}

struct StubRasterizer: PlanRasterizing {
    var fails = false

    func png(for plan: FloorPlanModel) throws -> Data {
        guard !fails else { throw StubExportError.port }
        return Data("stub png".utf8)
    }
}

struct StubModelExporter: ModelExporting {
    var fails = false

    func usdz(for record: ScanRecord, to destination: URL) async throws {
        guard !fails else { throw StubExportError.port }
        try Data("stub usdz".utf8).write(to: destination)
    }
}

enum ExportTestFiles {
    enum Failure: Error, Equatable {
        case unzip(Int32)
        case enumeration
    }

    static func unzip(_ archive: URL, into directory: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = [
            "-q",
            "-o",
            archive.path(percentEncoded: false),
            "-d",
            directory.path(percentEncoded: false),
        ]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure.unzip(process.terminationStatus)
        }
    }

    static func relativeFiles(in directory: URL) throws -> [String] {
        guard
            let enumerator = FileManager.default.enumerator(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey]
            )
        else {
            throw Failure.enumeration
        }
        var prefix = directory.standardizedFileURL.path(percentEncoded: false)
        if !prefix.hasSuffix("/") {
            prefix += "/"
        }
        var names: [String] = []
        for case let url as URL in enumerator {
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                continue
            }
            let path = url.standardizedFileURL.path(percentEncoded: false)
            names.append(String(path.dropFirst(prefix.count)))
        }
        return names.sorted()
    }
}
