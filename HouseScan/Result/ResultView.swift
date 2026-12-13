import SwiftUI
import UIKit

import HouseApplication
import HouseDomain

/// The result screen: the plan, the door directions, the 3D preview, the name and the exports.
struct ResultView: View {
    @State private var model: ResultViewModel

    init(model: ResultViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        @Bindable var model = model

        return Group {
            switch model.phase {
            case .loading:
                ProgressView()
            case .ready:
                ready(name: $model.nameDraft, level: $model.levelIndex)
            case .missing:
                ContentUnavailableView {
                    Label("스캔을 찾을 수 없습니다", systemImage: "questionmark.folder")
                } description: {
                    Text("삭제되었거나 저장되지 않은 스캔입니다.")
                }
            case .failed:
                ContentUnavailableView {
                    Label("스캔을 읽을 수 없습니다", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("저장된 구조 데이터를 읽지 못했습니다.")
                } actions: {
                    Button("다시 시도") {
                        Task { await model.load() }
                    }
                }
            }
        }
        .navigationTitle(model.name.isEmpty ? "결과" : model.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await model.load() }
        .sheet(item: $model.sheet, onDismiss: { model.dismissSheet() }) { sheet in
            switch sheet {
            case .doorEditor(let edit):
                DoorEditor(
                    door: edit.door,
                    current: model.override(for: edit.id),
                    saveFailed: model.doorSaveFailed,
                    onSelect: { swing in
                        Task { await model.setSwing(swing) }
                    },
                    onClear: {
                        Task { await model.setSwing(nil) }
                    }
                )
            case .share(let item):
                ShareSheet(url: item.url) {
                    model.dismissSheet()
                }
            case .modelPreview(let file):
                ModelPreview(url: file.url)
            }
        }
    }
}

private extension ResultView {
    func ready(name: Binding<String>, level: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            nameField(name: name)
            notices
            if model.hasLevels {
                levelPicker(level: level)
            }
            planArea
            actions
            shareNote
            statuses
        }
        .padding(16)
    }

    /// The 3D files are the scan RoomPlan produced, so a door direction never reaches them.
    var shareNote: some View {
        Text("3D 모델에는 문 방향이 반영되지 않습니다. 문 방향은 평면도와 구조 데이터에만 들어갑니다.")
            .font(.caption2)
            .foregroundStyle(.secondary)
    }

    func nameField(name: Binding<String>) -> some View {
        HStack(spacing: 8) {
            TextField("스캔 이름", text: name)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.done)
                .onSubmit { Task { await model.commitName() } }
                .accessibilityIdentifier("scan-name-field")

            Button("저장") {
                Task { await model.commitName() }
            }
            .buttonStyle(.bordered)
            .disabled(model.isSavingName)
        }
    }

    @ViewBuilder
    var notices: some View {
        Text("방 \(model.roomCount)개 · \(model.name)")
            .font(.footnote)
            .foregroundStyle(.secondary)

        if model.isPartial {
            notice(
                "부분 결과입니다. 스캔이 끝까지 병합되지 않아 완료된 방만 들어 있습니다.",
                systemImage: "exclamationmark.triangle",
                identifier: "partial-notice"
            )
        }

        if !model.detachedDoors.isEmpty {
            notice(
                "벽을 찾지 못한 문 \(model.detachedDoors.count)개가 있습니다. 이 문은 위치만 표시되며, 해당 구간을 다시 스캔해야 합니다.",
                systemImage: "arrow.triangle.2.circlepath",
                identifier: "detached-notice"
            )
        }
    }

    func notice(_ text: String, systemImage: String, identifier: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: systemImage)
        }
        .font(.footnote)
        .foregroundStyle(.orange)
        .accessibilityIdentifier(identifier)
    }

    func levelPicker(level: Binding<Int>) -> some View {
        Picker("층", selection: level) {
            ForEach(Array(model.plans.enumerated()), id: \.offset) { index, plan in
                Text("\(plan.index + 1)층").tag(index)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("level-picker")
    }

    @ViewBuilder
    var planArea: some View {
        if let plan = model.plan {
            FloorPlanView(
                plan: plan,
                selectedDoorID: model.selectedDoorID,
                onSelectDoor: { doorID in model.selectDoor(doorID) }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(uiColor: .secondarySystemBackground))
            )
            .overlay(alignment: .bottomLeading) {
                Text("문을 탭하면 경첩과 열림 방향을 정할 수 있습니다")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(8)
            }
            .accessibilityIdentifier("floor-plan")
        } else {
            ContentUnavailableView(
                "그릴 평면도가 없습니다",
                systemImage: "square.dashed",
                description: Text("완료된 방이 없어 평면도를 만들지 못했습니다.")
            )
        }
    }

    var actions: some View {
        HStack(spacing: 12) {
            Button {
                Task { await model.preparePreview() }
            } label: {
                Label("3D 미리보기", systemImage: "cube")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(model.isPreparingPreview)
            .accessibilityIdentifier("model-preview")

            Menu {
                Button("전체 묶음") { Task { await model.export(.bundle) } }
                Button("3D 모델") { Task { await model.export(.model3D) } }
                Text("문 방향은 2D 파일에만 반영됩니다")
                Button("평면도") { Task { await model.export(.plan2D) } }
                Button("구조 데이터") { Task { await model.export(.data) } }
            } label: {
                Label("공유", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.exporting != nil)
            .accessibilityIdentifier("share-menu")
        }
    }

    @ViewBuilder
    var statuses: some View {
        if model.isPreparingPreview {
            HStack(spacing: 8) {
                ProgressView()
                Text("3D 모델을 만드는 중입니다")
                    .font(.footnote)
            }
            .accessibilityIdentifier("preview-progress")
        }

        if model.previewFailed {
            failureText(
                "3D 모델을 만들지 못했습니다. 구조 데이터를 읽을 수 없어 미리보기를 열지 않습니다.",
                identifier: "preview-failure"
            )
        }

        if let exporting = model.exporting {
            HStack(spacing: 8) {
                ProgressView()
                Text("\(ResultViewModel.label(for: exporting)) 내보내는 중입니다")
                    .font(.footnote)
            }
            .accessibilityIdentifier("export-progress")
        }

        if let exportFailure = model.exportFailure {
            failureText(exportFailure, identifier: "export-failure")
        }

        if model.nameSaveFailed {
            failureText("이름을 저장하지 못했습니다", identifier: "name-failure")
        }
    }

    func failureText(_ text: String, identifier: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.red)
            .accessibilityIdentifier(identifier)
    }
}
