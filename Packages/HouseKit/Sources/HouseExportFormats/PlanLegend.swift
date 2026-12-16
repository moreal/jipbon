import Foundation
import HouseDomain

/// The legend of a plan drawing: one sample and one short English label per symbol the drawing
/// uses. Every plan draws walls, so Wall is always listed.
public enum PlanLegend {
    public enum Kind: String, Sendable, CaseIterable {
        case wall
        case wallEnd
        case door
        case detachedDoor
        case window
        case passage
    }

    /// The line that sits under the legend and says what a wall-end mark means.
    public static let wallEndNote = "Each wall runs between two wall-end marks."

    /// The second line under the legend: what the number printed along a wall is.
    public static let wallLengthNote = "The number along each wall is its length in meters."

    public struct Item: Sendable, Equatable {
        public var kind: Kind
        public var label: String

        public init(kind: Kind, label: String) {
            self.kind = kind
            self.label = label
        }
    }

    public static func items(for plan: FloorPlanModel) -> [Item] {
        var items = [
            Item(kind: .wall, label: "Wall"),
            Item(kind: .wallEnd, label: "Wall end"),
        ]
        if plan.doors.contains(where: { !$0.isDetached }) {
            items.append(Item(kind: .door, label: "Door"))
        }
        if plan.doors.contains(where: \.isDetached) {
            items.append(Item(kind: .detachedDoor, label: "Door (no wall found)"))
        }
        if !plan.windows.isEmpty {
            items.append(Item(kind: .window, label: "Window"))
        }
        if !plan.passages.isEmpty {
            items.append(Item(kind: .passage, label: "Opening"))
        }
        return items
    }
}
