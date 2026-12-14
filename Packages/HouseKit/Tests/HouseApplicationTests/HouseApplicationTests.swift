import Foundation
import XCTest

import HouseApplication
import HouseDomain
import HouseInfrastructure

final class HouseApplicationTests: XCTestCase {
    func testBundleFailsWholeWhenOneFormatFails() async throws {
        let root = try makeRoot()
        defer { remove(root) }
        let scan = ScanRecordFixture.oneRoom()
        let useCase = exporter(at: root, rasterizer: StubRasterizer(fails: true))

        do {
            let url = try await useCase.execute(.bundle, scanID: scan.summary.id)
            XCTFail("a failed bundle was returned at \(url.path(percentEncoded: false))")
        } catch let failure as ExportFormatError {
            XCTAssertEqual(failure.format, .png)
            XCTAssertTrue(failure.description.contains("PNG"))
        } catch {
            XCTFail("the export failed with \(error) instead of naming PNG")
        }

        let left = try FileManager.default.contentsOfDirectory(atPath: root.path(percentEncoded: false))
        XCTAssertEqual(left, [], "the temporary directory survived a failed export")
    }

    func testBundleContainsEveryFile() async throws {
        let root = try makeRoot()
        defer { remove(root) }
        let scan = ScanRecordFixture.oneRoom()
        let useCase = exporter(at: root)

        let archive = try await useCase.execute(.bundle, scanID: scan.summary.id)
        XCTAssertEqual(archive.lastPathComponent, "\(scan.summary.name).zip")
        XCTAssertTrue(FileManager.default.fileExists(atPath: archive.path(percentEncoded: false)))

        let unpacked = root.appending(path: "unpacked", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)
        try ExportTestFiles.unzip(archive, into: unpacked)

        let paths = try ExportTestFiles.relativeFiles(in: unpacked)
        let folders = Set(paths.compactMap { $0.split(separator: "/").first.map(String.init) })
        XCTAssertEqual(folders, [scan.summary.name], "the archive holds one folder named after the scan")

        let names = paths.map { path in
            String(path.dropFirst(scan.summary.name.count + 1))
        }.sorted()
        XCTAssertEqual(
            names,
            [
                "README.md",
                "house.json",
                "model.obj",
                "model.usdz",
                "plan.dxf",
                "plan.png",
                "plan.svg",
                "source/roomplan.json",
            ]
        )

        let folder = unpacked.appending(path: scan.summary.name, directoryHint: .isDirectory)
        let source = folder
            .appending(path: "source", directoryHint: .isDirectory)
            .appending(path: "roomplan.json")
        XCTAssertEqual(try Data(contentsOf: source), ScanRecordFixture.structureBytes)

        let readme = try String(contentsOf: folder.appending(path: "README.md"), encoding: .utf8)
        XCTAssertTrue(readme.contains("house.json"))
        XCTAssertTrue(readme.contains("model.usdz"))
        XCTAssertTrue(readme.contains("source/roomplan.json"))
    }

    func testEachKindExportsOnlyItsFiles() async throws {
        let root = try makeRoot()
        defer { remove(root) }
        let scan = ScanRecordFixture.oneRoom()
        let useCase = exporter(at: root)

        let model = try await useCase.execute(.model3D, scanID: scan.summary.id)
        XCTAssertTrue(model.hasDirectoryPath)
        XCTAssertEqual(try ExportTestFiles.relativeFiles(in: model), ["model.obj", "model.usdz"])

        let plan = try await useCase.execute(.plan2D, scanID: scan.summary.id)
        XCTAssertTrue(plan.hasDirectoryPath)
        XCTAssertEqual(try ExportTestFiles.relativeFiles(in: plan), ["plan.dxf", "plan.png", "plan.svg"])

        let data = try await useCase.execute(.data, scanID: scan.summary.id)
        XCTAssertTrue(data.hasDirectoryPath)
        XCTAssertEqual(try ExportTestFiles.relativeFiles(in: data), ["README.md", "house.json"])

        XCTAssertEqual(
            Set([model, plan, data].map { $0.deletingLastPathComponent() }).count,
            3,
            "each export gets its own working directory"
        )
    }

    func testReadmeFileListMatchesExportKind() async throws {
        let root = try makeRoot()
        defer { remove(root) }
        let scan = ScanRecordFixture.oneRoom()
        let useCase = exporter(at: root)

        let data = try await useCase.execute(.data, scanID: scan.summary.id)
        let dataReadme = try String(
            contentsOf: data.appending(path: "README.md"),
            encoding: .utf8
        )
        XCTAssertEqual(
            listedFiles(in: dataReadme),
            try ExportTestFiles.relativeFiles(in: data),
            "the README of a data export does not list exactly its files"
        )
        XCTAssertFalse(dataReadme.contains("plan.dxf"), "a data export names plan.dxf")
        XCTAssertFalse(
            dataReadme.contains("millimet"),
            "a data export explains a file it does not hold"
        )

        let archive = try await useCase.execute(.bundle, scanID: scan.summary.id)
        let unpacked = root.appending(path: "unpacked", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)
        try ExportTestFiles.unzip(archive, into: unpacked)
        let folder = unpacked.appending(path: scan.summary.name, directoryHint: .isDirectory)
        let bundleReadme = try String(
            contentsOf: folder.appending(path: "README.md"),
            encoding: .utf8
        )
        XCTAssertEqual(
            listedFiles(in: bundleReadme),
            try ExportTestFiles.relativeFiles(in: folder),
            "the README of a bundle does not list exactly its files"
        )
        XCTAssertTrue(bundleReadme.contains("millimet"), "the bundle README does not explain plan.dxf")
    }

    /// The file names the README lists under its `## Files` heading.
    private func listedFiles(in readme: String) -> [String] {
        let lines = readme.components(separatedBy: "\n")
        guard let heading = lines.firstIndex(of: "## Files") else { return [] }

        var names: [String] = []
        for line in lines[(heading + 1)...] {
            if line.hasPrefix("## ") { break }
            let parts = line.components(separatedBy: "\u{0060}")
            if parts.count >= 3, parts[0].hasPrefix("- ") {
                names.append(parts[1])
            }
        }
        return names.sorted()
    }

    private func exporter(
        at root: URL,
        rasterizer: any PlanRasterizing = StubRasterizer(),
        modelExporter: any ModelExporting = StubModelExporter()
    ) -> ExportScan {
        ExportScan(
            repository: FakeScanRepository(records: [ScanRecordFixture.oneRoom()]),
            root: root,
            formatting: HouseExportFormatter(),
            rasterizer: rasterizer,
            archiver: ZipArchiver(),
            modelExporter: modelExporter
        )
    }

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "HouseApplicationTests", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func remove(_ root: URL) {
        try? FileManager.default.removeItem(at: root)
    }
}
