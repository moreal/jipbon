import Foundation

/// Turns one scanned scene and its door overrides into the house model. Pure: the same inputs
/// produce the same house.
public enum HouseBuilder {
    public static func build(
        scene: ScannedScene,
        overrides: [DoorOverride],
        info: ScanSummary
    ) -> House {
        let surfaces = deduplicated(scene.surfaces)
        let wallSurfaces = surfaces.filter { $0.kind == .wall }
        var wallsByID: [UUID: ScannedScene.Surface] = [:]
        for surface in wallSurfaces where wallsByID[surface.id] == nil {
            wallsByID[surface.id] = surface
        }

        let stories = Set(
            surfaces.map(\.story) + scene.sections.map(\.story) + scene.objects.map(\.story)
        )
        let levels = stories.sorted().map { story in
            House.Level(
                id: "level-\(story)",
                index: story,
                walls: wallSurfaces.filter { $0.story == story }.map(wall(from:)),
                openings: surfaces
                    .filter { isOpening($0.kind) && $0.story == story }
                    .map { opening(from: $0, walls: wallsByID, overrides: overrides) },
                floors: surfaces.filter { $0.kind == .floor && $0.story == story }.map(floor(from:)),
                spaces: scene.sections.filter { $0.story == story }.map(space(from:)),
                objects: scene.objects.filter { $0.story == story }.map(object(from:))
            )
        }

        return House(id: info.id, name: info.name, createdAt: info.createdAt, levels: levels)
    }

    private static func deduplicated(_ surfaces: [ScannedScene.Surface]) -> [ScannedScene.Surface] {
        var seen = Set<UUID>()
        return surfaces.filter { seen.insert($0.id).inserted }
    }

    private static func isOpening(_ kind: ScannedScene.Surface.Kind) -> Bool {
        switch kind {
        case .door, .window, .opening:
            return true
        case .wall, .floor:
            return false
        }
    }

    private static func wall(from surface: ScannedScene.Surface) -> House.Wall {
        let segment = ScanAxisConvention.surfaceSegment(
            transform: surface.transform,
            dimensions: surface.dimensions
        )
        return House.Wall(
            id: surface.id,
            start: segment.start,
            end: segment.end,
            baseElevation: ScanAxisConvention.bottomElevation(
                transform: surface.transform,
                dimensions: surface.dimensions
            ),
            height: ScanAxisConvention.surfaceHeight(surface.dimensions),
            confidence: surface.confidence
        )
    }

    private static func opening(
        from surface: ScannedScene.Surface,
        walls: [UUID: ScannedScene.Surface],
        overrides: [DoorOverride]
    ) -> House.Opening {
        let width = ScanAxisConvention.surfaceWidth(surface.dimensions)
        let height = ScanAxisConvention.surfaceHeight(surface.dimensions)
        let own = ScanAxisConvention.surfaceSegment(
            transform: surface.transform,
            dimensions: surface.dimensions
        )
        let bottom = ScanAxisConvention.bottomElevation(
            transform: surface.transform,
            dimensions: surface.dimensions
        )

        var start = own.start
        var end = own.end
        var wallID: UUID?
        var offset: Double?
        var sillHeight = bottom

        if let parentID = surface.parentID, let wall = walls[parentID] {
            let wallSegment = ScanAxisConvention.surfaceSegment(
                transform: wall.transform,
                dimensions: wall.dimensions
            )
            let direction = unitVector(from: wallSegment.start, to: wallSegment.end)
            let startAlong = projection(of: own.start, from: wallSegment.start, direction: direction)
            let endAlong = projection(of: own.end, from: wallSegment.start, direction: direction)
            if endAlong < startAlong {
                swap(&start, &end)
            }
            offset = (startAlong + endAlong) / 2
            wallID = parentID
            sillHeight = bottom - ScanAxisConvention.bottomElevation(
                transform: wall.transform,
                dimensions: wall.dimensions
            )
        }

        var scannedOpen: Bool?
        var swing: House.Opening.Swing?
        if case .door(let isOpen) = surface.kind {
            scannedOpen = isOpen
            if let override = overrides.first(where: { $0.doorID == surface.id }) {
                swing = House.Opening.Swing(
                    hinge: override.hinge,
                    side: override.side,
                    source: .user
                )
            }
        }

        return House.Opening(
            id: surface.id,
            kind: kind(of: surface.kind),
            wallID: wallID,
            offset: offset,
            width: width,
            sillHeight: sillHeight,
            height: height,
            start: start,
            end: end,
            scannedOpen: scannedOpen,
            swing: swing
        )
    }

    private static func kind(of kind: ScannedScene.Surface.Kind) -> House.Opening.Kind {
        switch kind {
        case .door:
            return .door
        case .window:
            return .window
        case .opening, .wall, .floor:
            return .opening
        }
    }

    private static func floor(from surface: ScannedScene.Surface) -> House.Floor {
        let polygon: [Point2] = surface.polygonCorners.isEmpty
            ? ScanAxisConvention.surfaceRectangle(
                transform: surface.transform,
                dimensions: surface.dimensions
            )
            : surface.polygonCorners.map {
                ScanAxisConvention.planPoint(transform: surface.transform, local: $0)
            }
        return House.Floor(id: surface.id, polygon: polygon)
    }

    private static func space(from section: ScannedScene.Section) -> House.Space {
        let center = ScanAxisConvention.housePoint(fromWorld: section.center)
        return House.Space(
            id: section.id,
            label: section.label,
            center: Point2(x: center.x, y: center.y)
        )
    }

    private static func object(from object: ScannedScene.Object) -> House.Object {
        House.Object(
            id: object.id,
            category: object.category,
            center: ScanAxisConvention.housePoint(
                fromWorld: ScanAxisConvention.center(of: object.transform)
            ),
            size: ScanAxisConvention.objectSize(object.dimensions),
            rotation: ScanAxisConvention.rotationAboutUpAxis(transform: object.transform)
        )
    }

    private static func unitVector(from start: Point2, to end: Point2) -> Point2 {
        let length = hypot(end.x - start.x, end.y - start.y)
        guard length > 0 else {
            return Point2(x: 1, y: 0)
        }
        return Point2(x: (end.x - start.x) / length, y: (end.y - start.y) / length)
    }

    private static func projection(of point: Point2, from origin: Point2, direction: Point2) -> Double {
        (point.x - origin.x) * direction.x + (point.y - origin.y) * direction.y
    }
}
