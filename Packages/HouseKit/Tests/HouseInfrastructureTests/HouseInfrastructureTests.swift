import Foundation
import ImageIO
import XCTest

import HouseDomain
import HouseInfrastructure
import HouseTestFixtures

final class HouseInfrastructureTests: XCTestCase {
    func testZipRoundTrip() throws {
        let root = try makeRoot()
        defer { remove(root) }

        let source = root.appending(path: "bundle", directoryHint: .isDirectory)
        let nested = source.appending(path: "source", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)

        let expected: [String: Data] = [
            "house.json": Data("{\"format\":\"house-interchange\"}".utf8),
            "plan.svg": Data("<svg/>".utf8),
            "source/roomplan.json": Data("raw capture bytes".utf8),
        ]
        for (name, data) in expected {
            try data.write(to: source.appending(path: name))
        }

        let archive = root.appending(path: "bundle.zip")
        try ZipArchiver().zip(directory: source, to: archive)

        let bytes = try Data(contentsOf: archive)
        XCTAssertGreaterThan(bytes.count, 0)
        XCTAssertEqual(Array(bytes.prefix(4)), [0x50, 0x4B, 0x03, 0x04], "the file is not a ZIP archive")

        let unpacked = root.appending(path: "unpacked", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = [
            "-q",
            archive.path(percentEncoded: false),
            "-d",
            unpacked.path(percentEncoded: false),
        ]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "unzip rejected the archive")

        let paths = try relativeFiles(in: unpacked)
        let roots = Set(paths.compactMap { $0.split(separator: "/").first.map(String.init) })
        XCTAssertEqual(roots, ["bundle"], "the archive keeps the folder name")

        let names = Set(
            paths.compactMap { path -> String? in
                guard let separator = path.firstIndex(of: "/") else { return nil }
                return String(path[path.index(after: separator)...])
            }
        )
        XCTAssertEqual(names, Set(expected.keys))

        for (name, data) in expected {
            let restored = unpacked.appending(path: "bundle").appending(path: name)
            XCTAssertEqual(try Data(contentsOf: restored), data, "\(name) changed in the archive")
        }
    }

    func testPNGHasExpectedSize() throws {
        let house = HouseBuilder.build(
            scene: HouseTestFixtures.OneRoom.scene,
            overrides: [],
            info: HouseTestFixtures.OneRoom.summary
        )
        let level = try XCTUnwrap(house.levels.first)
        let plan = FloorPlanProjector.project(level)

        let png = try CoreGraphicsPlanRasterizer().png(for: plan)
        XCTAssertFalse(png.isEmpty)
        XCTAssertEqual(Array(png.prefix(8)), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])

        let source = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
        let properties = try XCTUnwrap(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        )
        let width = try XCTUnwrap(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try XCTUnwrap(properties[kCGImagePropertyPixelHeight] as? Int)

        XCTAssertEqual(max(width, height), CoreGraphicsPlanRasterizer.longSide)
        XCTAssertEqual(width, CoreGraphicsPlanRasterizer.longSide)

        let margin = CoreGraphicsPlanRasterizer.marginMeters
        let longSpan = plan.bounds.width + 2 * margin
        let shortSpan = plan.bounds.height + 2 * margin
        let wantedHeight = Int(
            (Double(CoreGraphicsPlanRasterizer.longSide) * shortSpan / longSpan).rounded()
        )
        XCTAssertEqual(height, wantedHeight)
        XCTAssertLessThan(height, CoreGraphicsPlanRasterizer.longSide)
    }

    func testScaleBarLabelStatesTheWholeBar() {
        let label = CoreGraphicsPlanRasterizer.scaleBarLabel(1)
        XCTAssertEqual(label, "whole bar = 1 m")
        XCTAssertEqual(CoreGraphicsPlanRasterizer.scaleBarLabel(0.5), "whole bar = 0.5 m")
        XCTAssertEqual(CoreGraphicsPlanRasterizer.scaleBarLabel(2), "whole bar = 2 m")
    }

    private func relativeFiles(in directory: URL) throws -> [String] {
        let enumerator = try XCTUnwrap(
            FileManager.default.enumerator(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey]
            )
        )
        var prefix = directory.standardizedFileURL.path(percentEncoded: false)
        if !prefix.hasSuffix("/") {
            prefix += "/"
        }
        var names: [String] = []
        for case let url as URL in enumerator {
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                continue
            }
            names.append(String(url.standardizedFileURL.path(percentEncoded: false).dropFirst(prefix.count)))
        }
        return names.sorted()
    }

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "HouseInfrastructureTests", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func remove(_ root: URL) {
        try? FileManager.default.removeItem(at: root)
    }
}
