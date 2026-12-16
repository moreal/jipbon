import Foundation
import HouseDomain

/// Writes the house-interchange document. This type owns the field names and the version; the
/// domain type can change without changing the file. There is deliberately no reader.
public enum HouseJSONWriter {
    public static let format = "house-interchange"
    public static let version = "1.0"
    public static let units = "meter"
    public static let up = "+z"
    public static let generatorName = "HouseScan"
    public static let generatorVersion = "1.0.0"
    public static let generatorSource = "RoomPlan"

    public static func write(_ house: House) -> Data {
        var document = CanonicalJSON.string(from: value(for: house))
        document += "\n"
        return Data(document.utf8)
    }

    private static func value(for house: House) -> JSONValue {
        .object([
            "format": .string(format),
            "version": .string(version),
            "units": .string(units),
            "up": .string(up),
            "generator": .object([
                "name": .string(generatorName),
                "version": .string(generatorVersion),
                "source": .string(generatorSource),
            ]),
            "id": .string(house.id.uuidString),
            "name": .string(house.name),
            "createdAt": .string(timestamp(house.createdAt)),
            "levels": .array(house.levels.map(value(for:))),
        ])
    }

    private static func value(for level: House.Level) -> JSONValue {
        .object([
            "id": .string(level.id),
            "index": .number(Double(level.index)),
            "walls": .array(level.walls.map(value(for:))),
            "openings": .array(level.openings.map(value(for:))),
            "floors": .array(level.floors.map(value(for:))),
            "spaces": .array(level.spaces.map(value(for:))),
            "objects": .array(level.objects.map(value(for:))),
        ])
    }

    private static func value(for wall: House.Wall) -> JSONValue {
        .object([
            "id": .string(wall.id.uuidString),
            "start": point(wall.start),
            "end": point(wall.end),
            "length": .number(wall.length),
            "baseElevation": .number(wall.baseElevation),
            "height": .number(wall.height),
            "confidence": .string(wall.confidence.rawValue),
        ])
    }

    private static func value(for opening: House.Opening) -> JSONValue {
        var fields: [String: JSONValue] = [
            "id": .string(opening.id.uuidString),
            "kind": .string(opening.kind.rawValue),
            "wallId": opening.wallID.map { .string($0.uuidString) } ?? .null,
            "offset": opening.offset.map { .number($0) } ?? .null,
            "width": .number(opening.width),
            "sillHeight": .number(opening.sillHeight),
            "height": .number(opening.height),
            "start": point(opening.start),
            "end": point(opening.end),
            "swing": opening.swing.map(value(for:)) ?? .null,
        ]
        if let scannedOpen = opening.scannedOpen {
            fields["scannedOpen"] = .bool(scannedOpen)
        }
        return .object(fields)
    }

    private static func value(for swing: House.Opening.Swing) -> JSONValue {
        .object([
            "hinge": .string(swing.hinge.rawValue),
            "side": .string(swing.side.rawValue),
            "source": .string(swing.source.rawValue),
        ])
    }

    private static func value(for floor: House.Floor) -> JSONValue {
        .object([
            "id": .string(floor.id.uuidString),
            "polygon": .array(floor.polygon.map(point)),
        ])
    }

    private static func value(for space: House.Space) -> JSONValue {
        .object([
            "id": .string(space.id.uuidString),
            "label": .string(space.label.rawValue),
            "center": point(space.center),
        ])
    }

    private static func value(for object: House.Object) -> JSONValue {
        .object([
            "id": .string(object.id.uuidString),
            "category": .string(object.category),
            "center": .array([.number(object.center.x), .number(object.center.y), .number(object.center.z)]),
            "size": .array([.number(object.size.x), .number(object.size.y), .number(object.size.z)]),
            "rotation": .number(object.rotation),
        ])
    }

    private static func point(_ point: Point2) -> JSONValue {
        .array([.number(point.x), .number(point.y)])
    }

    private static func timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
