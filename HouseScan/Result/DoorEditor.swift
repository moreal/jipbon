import SwiftUI

import HouseDomain

/// Offers the four hinge and side combinations of one door. Every option is drawn by the projector
/// the floor plan uses, so the choice looks exactly like the plan it produces.
struct DoorEditor: View {
    let door: FloorPlanModel.Door
    let current: DoorOverride?
    let saveFailed: Bool
    let onSelect: (DoorOverride) -> Void
    let onClear: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("경첩이 붙는 끝과 문이 열리는 쪽을 고르세요.")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(DoorOption.all) { option in
                            optionButton(option)
                        }
                    }

                    Button(role: .destructive) {
                        onClear()
                    } label: {
                        Label("방향 지우기", systemImage: "eraser")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(current == nil)
                    .accessibilityIdentifier("door-clear")

                    if saveFailed {
                        Text("문 방향을 저장하지 못했습니다")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("door-save-failure")
                    }
                }
                .padding(16)
            }
            .navigationTitle("문 방향")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
            }
        }
    }

    private func optionButton(_ option: DoorOption) -> some View {
        let chosen = option.override(for: door.id)
        let isCurrent = current == chosen

        return Button {
            onSelect(chosen)
        } label: {
            VStack(spacing: 8) {
                DoorThumbnail(plan: option.plan(for: door))
                    .frame(height: 90)
                Text(option.hingeTitle)
                    .font(.footnote)
                Text(option.sideTitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isCurrent ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isCurrent ? Color.accentColor : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("door-option-\(option.id)")
        .accessibilityLabel("\(option.hingeTitle), \(option.sideTitle)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

private struct DoorThumbnail: View {
    let plan: FloorPlanModel

    var body: some View {
        Canvas { context, size in
            var flipped = context
            flipped.translateBy(x: 0, y: size.height)
            flipped.scaleBy(x: 1, y: -1)
            FloorPlanRenderer.draw(
                plan: plan,
                viewport: FloorPlanGeometry.fittedViewport(plan, in: size, padding: 12),
                selectedDoorID: nil,
                in: &flipped
            )
        }
    }
}
