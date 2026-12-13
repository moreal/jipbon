#if DEBUG
import Foundation
import simd

import HouseApplication
import HouseDomain
import HouseInfrastructure

/// Two saved scans for a simulator, which cannot scan. The launch argument -sampleScans seeds them
/// once; the whole folder is compiled out of release builds.
enum DebugSampleScans {
    static let launchArgument = "-sampleScans"

    /// Which scene the marker bytes of a capture stand for.
    struct Marker: Codable {
        var sample: String
    }

    enum Sample: String {
        case twoRooms = "two-rooms"
        case firstRoom = "first-room"
    }

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    /// Seeds the samples once, so a scan the user deletes stays deleted.
    static func seedIfRequested(repository: FileScanRepository) async {
        guard isRequested else { return }

        let marker = repository.root.appending(path: "sample-scans")
        guard !FileManager.default.fileExists(atPath: marker.path(percentEncoded: false)) else {
            return
        }

        for record in records() {
            try? await repository.save(record)
        }

        try? FileManager.default.createDirectory(
            at: repository.root,
            withIntermediateDirectories: true
        )
        try? Data().write(to: marker, options: .atomic)
    }

    static func records() -> [ScanRecord] {
        let older = Date(timeIntervalSince1970: 1_766_500_000)
        let newer = older.addingTimeInterval(3_600)

        let complete = ScanRecord(
            summary: ScanSummary(
                id: constantID(41),
                name: "샘플 스캔 · 방 두 개",
                createdAt: older,
                modifiedAt: older,
                roomCount: 2,
                isPartial: false
            ),
            structure: StructureCapture(
                id: constantID(31),
                scene: scene(.twoRooms),
                raw: RawCapture(
                    id: constantID(31),
                    kind: .structure,
                    data: markerData(for: .twoRooms)
                )
            )
        )

        let partial = ScanRecord(
            summary: ScanSummary(
                id: constantID(42),
                name: "샘플 스캔 · 부분 결과",
                createdAt: newer,
                modifiedAt: newer,
                roomCount: 1,
                isPartial: true
            ),
            rooms: [
                RoomCapture(
                    id: constantID(32),
                    scene: scene(.firstRoom),
                    raw: RawCapture(
                        id: constantID(32),
                        kind: .room,
                        data: markerData(for: .firstRoom)
                    )
                )
            ]
        )

        return [complete, partial]
    }

    static func scene(for sample: String) -> ScannedScene? {
        guard let sample = Sample(rawValue: sample) else { return nil }
        return scene(sample)
    }

    static func scene(_ sample: Sample) -> ScannedScene {
        switch sample {
        case .twoRooms:
            return ScannedScene(
                surfaces: surfaces(includeSecondRoom: true),
                sections: sections(includeSecondRoom: true)
            )
        case .firstRoom:
            return ScannedScene(
                surfaces: surfaces(includeSecondRoom: false),
                sections: sections(includeSecondRoom: false)
            )
        }
    }

    /// The marker a capture file holds. Only the debug decoder reads it.
    static func markerData(for sample: Sample) -> Data {
        (try? JSONEncoder().encode(Marker(sample: sample.rawValue))) ?? Data()
    }
}

private extension DebugSampleScans {
    static func constantID(_ value: Int) -> UUID {
        let tail = String(format: "%012d", value)
        return UUID(uuidString: "00000000-0000-4000-8000-" + tail) ?? UUID()
    }

    /// Two rooms that share a wall with a door, one window, one detached door and one passage.
    static func surfaces(includeSecondRoom: Bool) -> [ScannedScene.Surface] {
        let firstWall = constantID(1)
        let sharedWall = constantID(2)
        let topWall = constantID(3)

        var surfaces = [
            surface(
                id: firstWall,
                kind: .wall,
                from: Point2(x: 0, y: 0),
                to: Point2(x: 4, y: 0),
                height: 2.4
            ),
            surface(
                id: sharedWall,
                kind: .wall,
                from: Point2(x: 4, y: 0),
                to: Point2(x: 4, y: 3),
                height: 2.4
            ),
            surface(
                id: topWall,
                kind: .wall,
                from: Point2(x: 4, y: 3),
                to: Point2(x: 0, y: 3),
                height: 2.4
            ),
            surface(
                id: constantID(4),
                kind: .wall,
                from: Point2(x: 0, y: 3),
                to: Point2(x: 0, y: 0),
                height: 2.4
            ),
            surface(
                id: constantID(11),
                kind: .window,
                from: Point2(x: 1, y: 0),
                to: Point2(x: 2.2, y: 0),
                base: 0.9,
                height: 1.2,
                parentID: firstWall
            ),
            surface(
                id: constantID(12),
                kind: .opening,
                from: Point2(x: 2.6, y: 3),
                to: Point2(x: 3.4, y: 3),
                height: 2.1,
                parentID: topWall
            ),
            surface(
                id: constantID(13),
                kind: .door(isOpen: false),
                from: Point2(x: 4, y: 0.6),
                to: Point2(x: 4, y: 1.5),
                height: 2.1,
                parentID: sharedWall
            ),
            surface(
                id: constantID(14),
                kind: .door(isOpen: true),
                from: Point2(x: 2, y: 1.5),
                to: Point2(x: 2, y: 2.4),
                height: 2.1
            ),
        ]

        guard includeSecondRoom else { return surfaces }
        surfaces += [
            surface(
                id: constantID(5),
                kind: .wall,
                from: Point2(x: 4, y: 0),
                to: Point2(x: 7, y: 0),
                height: 2.4
            ),
            surface(
                id: constantID(6),
                kind: .wall,
                from: Point2(x: 7, y: 0),
                to: Point2(x: 7, y: 3),
                height: 2.4
            ),
            surface(
                id: constantID(7),
                kind: .wall,
                from: Point2(x: 7, y: 3),
                to: Point2(x: 4, y: 3),
                height: 2.4
            ),
        ]
        return surfaces
    }

    static func sections(includeSecondRoom: Bool) -> [ScannedScene.Section] {
        var sections = [
            ScannedScene.Section(
                id: constantID(21),
                label: .livingRoom,
                center: worldPoint(Point2(x: 2, y: 1.5)),
                dimensions: simd_float3(repeating: 0)
            )
        ]
        if includeSecondRoom {
            sections.append(
                ScannedScene.Section(
                    id: constantID(22),
                    label: .bedroom,
                    center: worldPoint(Point2(x: 5.5, y: 1.5)),
                    dimensions: simd_float3(repeating: 0)
                )
            )
        }
        return sections
    }

    /// One surface standing on the plan line from start to end, in the frame RoomPlan reports.
    static func surface(
        id: UUID,
        kind: ScannedScene.Surface.Kind,
        from start: Point2,
        to end: Point2,
        base: Double = 0,
        height: Double,
        parentID: UUID? = nil
    ) -> ScannedScene.Surface {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = max((dx * dx + dy * dy).squareRoot(), 0.001)
        let ux = Float(dx / length)
        let uy = Float(dy / length)

        let transform = simd_float4x4(
            SIMD4<Float>(ux, 0, -uy, 0),
            SIMD4<Float>(0, 1, 0, 0),
            SIMD4<Float>(uy, 0, ux, 0),
            SIMD4<Float>(
                Float((start.x + end.x) / 2),
                Float(base + height / 2),
                Float(-(start.y + end.y) / 2),
                1
            )
        )

        return ScannedScene.Surface(
            id: id,
            kind: kind,
            transform: transform,
            dimensions: simd_float3(Float(length), Float(height), 0.15),
            parentID: parentID,
            polygonCorners: [],
            story: 0,
            confidence: .high
        )
    }

    static func worldPoint(_ plan: Point2) -> simd_float3 {
        simd_float3(Float(plan.x), 0, Float(-plan.y))
    }
}
#endif
