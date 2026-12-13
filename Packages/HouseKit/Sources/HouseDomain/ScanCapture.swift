import Foundation

public struct RawCapture: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case room
        case structure
    }

    public let id: UUID
    public let kind: Kind
    public let data: Data

    public init(id: UUID, kind: Kind, data: Data) {
        self.id = id
        self.kind = kind
        self.data = data
    }
}

public struct RoomCapture: Sendable, Equatable {
    public let id: UUID
    public let scene: ScannedScene
    public let raw: RawCapture

    public init(id: UUID, scene: ScannedScene, raw: RawCapture) {
        self.id = id
        self.scene = scene
        self.raw = raw
    }
}

public struct StructureCapture: Sendable, Equatable {
    public let id: UUID
    public let scene: ScannedScene
    public let raw: RawCapture

    public init(id: UUID, scene: ScannedScene, raw: RawCapture) {
        self.id = id
        self.scene = scene
        self.raw = raw
    }
}
