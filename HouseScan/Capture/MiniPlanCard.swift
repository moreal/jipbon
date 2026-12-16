import SwiftUI

import HouseApplication
import HouseDomain

/// A small live plan of the scan: the walls found so far, the length of each wall, and where the
/// camera stands and faces. It fits what it draws into its square, so the camera stays visible even
/// outside the walls.
struct MiniPlanCard: View {
    let livePlan: LiveFloorPlan
    /// True while tracking is lost, when the mark is the stale one.
    var isDimmed = false
    var side: CGFloat = 160

    private static let cornerRadius: CGFloat = 12
    private static let padding: CGFloat = 12
    private static let lengthFont: Font = .system(size: 9)
    /// Screen points per plan meter for a card that has only a camera to show.
    private static let cameraOnlyScale: Double = 60

    private var background: Color {
        Color(uiColor: .secondarySystemBackground)
    }

    var body: some View {
        Canvas { context, size in
            let viewport = viewport(in: size)

            var flipped = context
            flipped.translateBy(x: 0, y: size.height)
            flipped.scaleBy(x: 1, y: -1)

            if let plan = livePlan.model {
                FloorPlanRenderer.draw(
                    plan: plan,
                    viewport: viewport,
                    selectedDoorID: nil,
                    in: &flipped
                )
            }
            if let plan = livePlan.model {
                FloorPlanRenderer.drawLengths(
                    plan: plan,
                    viewport: viewport,
                    size: size,
                    font: Self.lengthFont,
                    background: background,
                    in: &context
                )
            }
            // The camera goes last, so no wall or label can hide where the user stands.
            if let pose = livePlan.pose {
                FloorPlanRenderer.drawPose(
                    pose: pose,
                    viewport: viewport,
                    background: background,
                    in: &flipped
                )
            }
        }
        .frame(width: side, height: side)
        .background(
            RoundedRectangle(cornerRadius: Self.cornerRadius)
                .fill(background)
        )
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Self.cornerRadius)
                .strokeBorder(.white.opacity(0.2), lineWidth: 1)
        )
        .opacity(isDimmed ? 0.45 : 1)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("현재 위치를 보여 주는 미니 평면도")
        .accessibilityHint("점은 지금 서 있는 위치, 쐐기는 바라보는 방향입니다")
    }

    private func viewport(in size: CGSize) -> PlanViewport {
        if let bounds = drawableBounds {
            return FloorPlanGeometry.fittedViewport(
                bounds: bounds,
                in: size,
                padding: Self.padding
            )
        }
        guard let pose = livePlan.pose else {
            return PlanViewport(scale: 1, rotation: 0, offset: Point2(x: 0, y: 0))
        }
        return PlanViewport(
            scale: Self.cameraOnlyScale,
            rotation: 0,
            offset: Point2(
                x: Double(size.width) / 2 - pose.point.x * Self.cameraOnlyScale,
                y: Double(size.height) / 2 - pose.point.y * Self.cameraOnlyScale
            )
        )
    }

    /// The walls plus the camera, so the card never cuts the mark off even when it stands outside
    /// the room. Both are needed: with neither there is nothing to fit.
    private var drawableBounds: FloorPlanModel.Bounds? {
        var lowest = Point2(x: .infinity, y: .infinity)
        var highest = Point2(x: -.infinity, y: -.infinity)
        var hasPoint = false

        func add(_ point: Point2) {
            lowest.x = min(lowest.x, point.x)
            lowest.y = min(lowest.y, point.y)
            highest.x = max(highest.x, point.x)
            highest.y = max(highest.y, point.y)
            hasPoint = true
        }

        if let plan = livePlan.model, !plan.wallSegments.isEmpty {
            add(plan.bounds.min)
            add(plan.bounds.max)
        }
        if let pose = livePlan.pose {
            add(pose.point)
        }

        return hasPoint ? FloorPlanModel.Bounds(min: lowest, max: highest) : nil
    }
}
