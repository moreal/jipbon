import Foundation
import simd

public struct ScannedScene: Sendable, Equatable {
    public var surfaces: [Surface]
    public var objects: [Object]
    public var sections: [Section]

    public init(
        surfaces: [Surface] = [],
        objects: [Object] = [],
        sections: [Section] = []
    ) {
        self.surfaces = surfaces
        self.objects = objects
        self.sections = sections
    }
}

extension ScannedScene {
    public struct Surface: Sendable, Equatable {
        public enum Kind: Sendable, Equatable {
            case wall
            case door(isOpen: Bool)
            case window
            case opening
            case floor
        }

        public enum Confidence: String, Sendable, Equatable {
            case low
            case medium
            case high
        }

        public let id: UUID
        public let kind: Kind
        public let transform: simd_float4x4
        public let dimensions: simd_float3
        public let parentID: UUID?
        public let polygonCorners: [simd_float3]
        public let story: Int
        public let confidence: Confidence

        public init(
            id: UUID,
            kind: Kind,
            transform: simd_float4x4,
            dimensions: simd_float3,
            parentID: UUID? = nil,
            polygonCorners: [simd_float3] = [],
            story: Int = 0,
            confidence: Confidence
        ) {
            self.id = id
            self.kind = kind
            self.transform = transform
            self.dimensions = dimensions
            self.parentID = parentID
            self.polygonCorners = polygonCorners
            self.story = story
            self.confidence = confidence
        }
    }
}

extension ScannedScene {
    public struct Object: Sendable, Equatable {
        public let id: UUID
        public let category: String
        public let transform: simd_float4x4
        public let dimensions: simd_float3
        public let story: Int

        public init(
            id: UUID,
            category: String,
            transform: simd_float4x4,
            dimensions: simd_float3,
            story: Int = 0
        ) {
            self.id = id
            self.category = category
            self.transform = transform
            self.dimensions = dimensions
            self.story = story
        }
    }
}

extension ScannedScene {
    public struct Section: Sendable, Equatable {
        public enum Label: String, Sendable, Equatable {
            case livingRoom
            case kitchen
            case diningRoom
            case bedroom
            case bathroom
            case unidentified
        }

        public let id: UUID
        public let label: Label
        public let center: simd_float3
        public let dimensions: simd_float3
        public let story: Int

        public init(
            id: UUID,
            label: Label,
            center: simd_float3,
            dimensions: simd_float3,
            story: Int = 0
        ) {
            self.id = id
            self.label = label
            self.center = center
            self.dimensions = dimensions
            self.story = story
        }
    }
}
