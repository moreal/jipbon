import SwiftUI

import HouseDomain

/// Draws one floor plan and lets the user zoom, pan and rotate it. A tap on a door hands the door
/// to the caller, which opens the direction editor.
struct FloorPlanView: View {
    let plan: FloorPlanModel
    var selectedDoorID: UUID?
    var onSelectDoor: (UUID) -> Void

    @State private var zoom: CGFloat = 1
    @State private var rotation: Double = 0
    @State private var pan: CGSize = .zero
    @State private var zoomStart: CGFloat = 1
    @State private var rotationStart: Double = 0
    @State private var panStart: CGSize = .zero

    private static let minimumZoom: CGFloat = 0.25
    private static let maximumZoom: CGFloat = 12
    private static let doorHitSize: CGFloat = 44

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let viewport = viewport(in: size)

            ZStack {
                Canvas { context, canvasSize in
                    var flipped = context
                    flipped.translateBy(x: 0, y: canvasSize.height)
                    flipped.scaleBy(x: 1, y: -1)
                    FloorPlanRenderer.draw(
                        plan: plan,
                        viewport: viewport,
                        selectedDoorID: selectedDoorID,
                        in: &flipped
                    )
                }
                .gesture(dragGesture)
                .simultaneousGesture(magnifyGesture.simultaneously(with: rotateGesture))
                .accessibilityElement()
                .accessibilityLabel("평면도")
                .accessibilityHint("두 손가락으로 확대와 회전, 한 손가락으로 이동합니다")

                ForEach(Array(plan.doors.enumerated()), id: \.element.id) { index, door in
                    doorHandle(index: index, door: door, viewport: viewport, size: size)
                }
            }
            .clipped()
        }
    }

    /// Maps plan meters to screen points that the flipped canvas draws with y pointing up.
    private func viewport(in size: CGSize) -> PlanViewport {
        let scale = FloorPlanGeometry.fitScale(plan, in: size) * zoom
        let center = FloorPlanGeometry.center(of: plan.bounds)
        let cosine = cos(rotation)
        let sine = sin(rotation)
        let mappedCenterX = Double(scale) * (center.x * cosine - center.y * sine)
        let mappedCenterY = Double(scale) * (center.x * sine + center.y * cosine)

        return PlanViewport(
            scale: Double(scale),
            rotation: rotation,
            offset: Point2(
                x: Double(size.width) / 2 + Double(pan.width) - mappedCenterX,
                y: Double(size.height) / 2 - Double(pan.height) - mappedCenterY
            )
        )
    }

    private func doorHandle(
        index: Int,
        door: FloorPlanModel.Door,
        viewport: PlanViewport,
        size: CGSize
    ) -> some View {
        let center = viewport.screenPoint(FloorPlanGeometry.center(of: door))

        return Button {
            onSelectDoor(door.id)
        } label: {
            Circle()
                .fill(Color.clear)
                .frame(width: Self.doorHitSize, height: Self.doorHitSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .position(x: center.x, y: Double(size.height) - center.y)
        .accessibilityIdentifier("door-\(index)")
        .accessibilityLabel(
            door.isDetached ? "벽을 찾지 못한 문 \(index + 1)" : "문 \(index + 1)"
        )
        .accessibilityHint("두 번 탭하면 문의 경첩과 열림 방향을 정합니다")
        .accessibilityAddTraits(selectedDoorID == door.id ? .isSelected : [])
    }
}

private extension FloorPlanView {
    var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                pan = CGSize(
                    width: panStart.width + value.translation.width,
                    height: panStart.height + value.translation.height
                )
            }
            .onEnded { _ in panStart = pan }
    }

    var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let zoomed = zoomStart * value.magnification
                zoom = min(max(zoomed, Self.minimumZoom), Self.maximumZoom)
            }
            .onEnded { _ in zoomStart = zoom }
    }

    var rotateGesture: some Gesture {
        RotateGesture()
            .onChanged { value in
                rotation = rotationStart + value.rotation.radians
            }
            .onEnded { _ in rotationStart = rotation }
    }
}

/// The scale and placement a plan uses when nothing has been zoomed or moved yet.
enum FloorPlanGeometry {
    static func center(of bounds: FloorPlanModel.Bounds) -> Point2 {
        Point2(
            x: (bounds.min.x + bounds.max.x) / 2,
            y: (bounds.min.y + bounds.max.y) / 2
        )
    }

    static func center(of door: FloorPlanModel.Door) -> Point2 {
        Point2(x: (door.start.x + door.end.x) / 2, y: (door.start.y + door.end.y) / 2)
    }

    /// Screen points per plan meter for a plan that fills the given size.
    static func fitScale(
        _ plan: FloorPlanModel,
        in size: CGSize,
        padding: CGFloat = 24
    ) -> CGFloat {
        let width = max(plan.bounds.width, 0.001)
        let height = max(plan.bounds.height, 0.001)
        let availableWidth = max(size.width - padding * 2, 1)
        let availableHeight = max(size.height - padding * 2, 1)
        return min(availableWidth / CGFloat(width), availableHeight / CGFloat(height))
    }

    static func fittedViewport(
        _ plan: FloorPlanModel,
        in size: CGSize,
        padding: CGFloat
    ) -> PlanViewport {
        let scale = Double(fitScale(plan, in: size, padding: padding))
        let center = center(of: plan.bounds)
        return PlanViewport(
            scale: scale,
            rotation: 0,
            offset: Point2(
                x: Double(size.width) / 2 - center.x * scale,
                y: Double(size.height) / 2 - center.y * scale
            )
        )
    }
}

/// Paints a plan model. It draws whatever the projector produced, so the screen, the thumbnail of
/// the door editor and the exported files all show the same symbols.
enum FloorPlanRenderer {
    private static let wallColor = Color.primary
    private static let windowColor = Color.blue
    private static let passageColor = Color.secondary
    private static let doorColor = Color.secondary
    private static let swingColor = Color.orange
    private static let detachedColor = Color.red
    private static let selectionColor = Color.accentColor

    private static let wallWidth: CGFloat = 3
    private static let symbolWidth: CGFloat = 1.5
    private static let arcWidth: CGFloat = 1
    private static let selectedWidth: CGFloat = 3.5

    static func draw(
        plan: FloorPlanModel,
        viewport: PlanViewport,
        selectedDoorID: UUID?,
        in context: inout GraphicsContext
    ) {
        for segment in plan.wallSegments {
            stroke(
                from: point(segment.start, viewport),
                to: point(segment.end, viewport),
                color: wallColor,
                width: wallWidth,
                in: &context
            )
        }

        for window in plan.windows {
            drawWindow(window, viewport: viewport, in: &context)
        }

        for passage in plan.passages {
            stroke(
                from: point(passage.start, viewport),
                to: point(passage.end, viewport),
                color: passageColor,
                width: symbolWidth,
                dash: [6, 4],
                in: &context
            )
        }

        for door in plan.doors {
            drawDoor(
                door,
                isSelected: door.id == selectedDoorID,
                viewport: viewport,
                in: &context
            )
        }
    }
}

private extension FloorPlanRenderer {
    static func drawWindow(
        _ window: FloorPlanModel.Opening,
        viewport: PlanViewport,
        in context: inout GraphicsContext
    ) {
        let start = point(window.start, viewport)
        let end = point(window.end, viewport)
        guard let axis = unitVector(from: start, to: end) else { return }

        let normal = CGPoint(x: -axis.y, y: axis.x)
        let gap: CGFloat = 3

        for direction in [gap, -gap] {
            stroke(
                from: offset(start, by: normal, direction),
                to: offset(end, by: normal, direction),
                color: windowColor,
                width: symbolWidth,
                in: &context
            )
        }
        for end in [start, end] {
            stroke(
                from: offset(end, by: normal, gap),
                to: offset(end, by: normal, -gap),
                color: windowColor,
                width: symbolWidth,
                in: &context
            )
        }
    }

    static func drawDoor(
        _ door: FloorPlanModel.Door,
        isSelected: Bool,
        viewport: PlanViewport,
        in context: inout GraphicsContext
    ) {
        let start = point(door.start, viewport)
        let end = point(door.end, viewport)

        let color: Color
        let width: CGFloat
        let dash: [CGFloat]
        if door.isDetached {
            color = detachedColor
            width = symbolWidth
            dash = [4, 3]
        } else if isSelected {
            color = selectionColor
            width = selectedWidth
            dash = []
        } else {
            color = doorColor
            width = symbolWidth
            dash = []
        }

        stroke(
            from: start,
            to: end,
            color: color,
            width: width,
            dash: dash,
            in: &context
        )

        if let axis = unitVector(from: start, to: end) {
            let normal = CGPoint(x: -axis.y, y: axis.x)
            let tick: CGFloat = 6
            for end in [start, end] {
                stroke(
                    from: offset(end, by: normal, tick),
                    to: offset(end, by: normal, -tick),
                    color: color,
                    width: width,
                    in: &context
                )
            }
        }

        guard let swing = door.swing else { return }
        stroke(
            from: point(swing.hinge, viewport),
            to: point(swing.leafEnd, viewport),
            color: swingColor,
            width: symbolWidth,
            in: &context
        )
        context.stroke(
            arcPath(swing, viewport: viewport),
            with: .color(swingColor),
            style: StrokeStyle(lineWidth: arcWidth, lineCap: .round)
        )
    }

    /// The quarter turn as a short polyline, so it turns with the viewport like everything else.
    static func arcPath(_ swing: FloorPlanModel.Swing, viewport: PlanViewport) -> Path {
        let center = point(swing.arcCenter, viewport)
        let radius = swing.radius * viewport.scale
        let steps = 24

        var path = Path()
        for step in 0...steps {
            let angle =
                swing.startAngle + swing.sweep * Double(step) / Double(steps) + viewport.rotation
            let position = CGPoint(
                x: center.x + cos(angle) * radius,
                y: center.y + sin(angle) * radius
            )
            if step == 0 {
                path.move(to: position)
            } else {
                path.addLine(to: position)
            }
        }
        return path
    }

    static func stroke(
        from start: CGPoint,
        to end: CGPoint,
        color: Color,
        width: CGFloat,
        dash: [CGFloat] = [],
        in context: inout GraphicsContext
    ) {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        context.stroke(
            path,
            with: .color(color),
            style: StrokeStyle(lineWidth: width, lineCap: .round, dash: dash)
        )
    }

    static func point(_ plan: Point2, _ viewport: PlanViewport) -> CGPoint {
        let screen = viewport.screenPoint(plan)
        return CGPoint(x: screen.x, y: screen.y)
    }

    static func unitVector(from start: CGPoint, to end: CGPoint) -> CGPoint? {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = (dx * dx + dy * dy).squareRoot()
        guard length > 0 else { return nil }
        return CGPoint(x: dx / length, y: dy / length)
    }

    static func offset(_ point: CGPoint, by normal: CGPoint, _ distance: CGFloat) -> CGPoint {
        CGPoint(x: point.x + normal.x * distance, y: point.y + normal.y * distance)
    }
}
