import Foundation
import ImageIO
import XCTest

import HouseDomain
import HouseExportFormats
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

    func testPNGDrawsTheLengthOfEveryWallBesideIt() throws {
        let house = HouseBuilder.build(
            scene: HouseTestFixtures.OneRoom.scene,
            overrides: [],
            info: HouseTestFixtures.OneRoom.summary
        )
        let level = try XCTUnwrap(house.levels.first)
        let plan = FloorPlanProjector.project(level)
        let pixels = try PlanPixels(png: CoreGraphicsPlanRasterizer().png(for: plan), plan: plan)

        XCTAssertEqual(plan.wallLengths.count, level.walls.count, "a wall has no length to print")
        for label in plan.wallLengths {
            let placement = try XCTUnwrap(WallLengthLayout.placement(for: label))
            let width = Double(label.text.count) * WallLengthLayout.meanAdvance * placement.fontSize
            let ink = pixels.darkPixels(
                around: placement.anchor,
                halfWidth: width / 2,
                halfHeight: placement.fontSize / 2
            )
            XCTAssertGreaterThan(
                ink,
                0,
                "no number is drawn beside wall \(label.wallID)"
            )
        }

        // The label of the north wall sits outside the room, so the same box on the other side of
        // that wall is empty: the number belongs to the wall, not to the middle of the plan.
        let north = try XCTUnwrap(
            plan.wallLengths.first { $0.wallID == HouseTestFixtures.OneRoom.wallNorth }
        )
        let northPlacement = try XCTUnwrap(WallLengthLayout.placement(for: north))
        let across = northPlacement.anchor.y - north.anchor.y
        let mirrored = Point2(
            x: northPlacement.anchor.x,
            y: northPlacement.anchor.y - 2 * across
        )
        XCTAssertEqual(
            pixels.darkPixels(
                around: mirrored,
                halfWidth: Double(north.text.count) * WallLengthLayout.meanAdvance
                    * northPlacement.fontSize / 2,
                halfHeight: northPlacement.fontSize / 2
            ),
            0,
            "the number beside a wall is drawn on both sides of it"
        )
    }

    func testScaleBarLabelStatesTheWholeBar() {
        let label = CoreGraphicsPlanRasterizer.scaleBarLabel(1)
        XCTAssertEqual(label, "whole bar = 1 m")
        XCTAssertEqual(CoreGraphicsPlanRasterizer.scaleBarLabel(0.5), "whole bar = 0.5 m")
        XCTAssertEqual(CoreGraphicsPlanRasterizer.scaleBarLabel(2), "whole bar = 2 m")
    }

    func testPNGMarksBothEndsOfEveryWall() throws {
        let house = HouseBuilder.build(
            scene: HouseTestFixtures.OneRoom.scene,
            overrides: [],
            info: HouseTestFixtures.OneRoom.summary
        )
        let level = try XCTUnwrap(house.levels.first)
        let plan = FloorPlanProjector.project(level)
        let pixels = try PlanPixels(png: CoreGraphicsPlanRasterizer().png(for: plan), plan: plan)
        let radius = CoreGraphicsPlanRasterizer.wallEndRadius

        XCTAssertEqual(plan.wallEnds.count, level.walls.count * 2)
        for wallEnd in plan.wallEnds {
            let wall = try XCTUnwrap(level.walls.first { $0.id == wallEnd.wallID })
            let length = hypot(wall.end.x - wall.start.x, wall.end.y - wall.start.y)
            let direction = Point2(
                x: (wall.end.x - wall.start.x) / length,
                y: (wall.end.y - wall.start.y) / length
            )
            let normal = Point2(
                x: -(wall.end.y - wall.start.y) / length,
                y: (wall.end.x - wall.start.x) / length
            )
            let inward = wallEnd.side == .start
                ? direction
                : Point2(x: -direction.x, y: -direction.y)
            // Just inside the dot but off both wall lines, so only the filled dot covers this
            // point: the wall strokes are 0.02 m wide and stop 0.03 m away.
            let onDot = Point2(
                x: wallEnd.point.x + (inward.x + normal.x) * radius * 0.6,
                y: wallEnd.point.y + (inward.y + normal.y) * radius * 0.6
            )
            // The same distance off the wall line, farther along the wall: no dot here.
            let inland = min(0.5, length / 2)
            let awayFromDot = Point2(
                x: wallEnd.point.x + normal.x * radius * 0.6 + inward.x * inland,
                y: wallEnd.point.y + normal.y * radius * 0.6 + inward.y * inland
            )

            XCTAssertLessThan(
                pixels.brightness(at: onDot),
                120,
                "no filled dot at the \(wallEnd.side.rawValue) of wall \(wallEnd.wallID)"
            )
            XCTAssertGreaterThan(
                pixels.brightness(at: awayFromDot),
                200,
                "the mark at the \(wallEnd.side.rawValue) of wall \(wallEnd.wallID) runs"
                    + " \(inland) m along the wall"
            )
        }
    }

    /// The pixels of a rendered plan, with the transform the rasterizer uses, so a test can ask
    /// about one plan point.
    private struct PlanPixels {
        private var width: Int
        private var height: Int
        private var pixels: [UInt8]
        private var scale: Double
        private var offsetX: Double
        private var offsetY: Double

        init(png: Data, plan: FloorPlanModel) throws {
            let source = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            let margin = CoreGraphicsPlanRasterizer.marginMeters
            let spanX = plan.bounds.width + 2 * margin
            let spanY = plan.bounds.height + 2 * margin
            let bandWidth = Double(image.width) * CoreGraphicsPlanRasterizer.legendWidthFraction
            let planScale = min(
                (Double(image.width) - bandWidth) / max(spanX, 0.001),
                Double(image.height) / max(spanY, 0.001)
            )

            width = image.width
            height = image.height
            scale = planScale
            offsetX = bandWidth + (margin - plan.bounds.min.x) * planScale
            offsetY = (Double(image.height) - spanY * planScale) / 2
                + (margin - plan.bounds.min.y) * planScale
            pixels = [UInt8](repeating: 0, count: width * height * 4)

            try pixels.withUnsafeMutableBytes { buffer in
                let context = try XCTUnwrap(
                    CGContext(
                        data: buffer.baseAddress,
                        width: width,
                        height: height,
                        bitsPerComponent: 8,
                        bytesPerRow: width * 4,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    ),
                    "the pixel buffer is not a bitmap context"
                )
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
        }

        /// The brightness of the pixel that covers a plan point, from 0 to 255.
        func brightness(at point: Point2) -> Int {
            let pixelX = Int((offsetX + point.x * scale).rounded())
            let pixelY = Int((offsetY + point.y * scale).rounded())
            guard pixelX >= 0, pixelX < width, pixelY >= 0, pixelY < height else { return -1 }
            let start = (pixelY * width + pixelX) * 4
            let total = Int(pixels[start]) + Int(pixels[start + 1]) + Int(pixels[start + 2])
            return total / 3
        }

        /// How many pixels darker than paper sit in a box of plan meters around a plan point.
        func darkPixels(around center: Point2, halfWidth: Double, halfHeight: Double) -> Int {
            // Row 0 of a bitmap is the top of the image, while the plan y axis points up, so the
            // row of a plan point is counted down from the height.
            func row(of planY: Double) -> Int {
                Int((Double(height) - 1 - (offsetY + planY * scale)).rounded())
            }
            let left = Int((offsetX + (center.x - halfWidth) * scale).rounded(.down))
            let right = Int((offsetX + (center.x + halfWidth) * scale).rounded(.up))
            let bottom = min(row(of: center.y - halfHeight), row(of: center.y + halfHeight))
            let top = max(row(of: center.y - halfHeight), row(of: center.y + halfHeight))
            var count = 0
            for pixelY in bottom...max(bottom, top) {
                for pixelX in left...max(left, right) {
                    guard pixelX >= 0, pixelX < width, pixelY >= 0, pixelY < height else { continue }
                    let start = (pixelY * width + pixelX) * 4
                    let total = Int(pixels[start]) + Int(pixels[start + 1]) + Int(pixels[start + 2])
                    if total / 3 < 160 {
                        count += 1
                    }
                }
            }
            return count
        }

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
