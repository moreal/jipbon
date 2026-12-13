import SwiftUI

struct ScanListView: View {
    @State private var model: ScanListViewModel
    private let makeCaptureViewModel: @MainActor () -> CaptureViewModel
    private let makeResultViewModel: @MainActor (UUID) -> ResultViewModel

    init(
        model: ScanListViewModel,
        makeCaptureViewModel: @escaping @MainActor () -> CaptureViewModel,
        makeResultViewModel: @escaping @MainActor (UUID) -> ResultViewModel
    ) {
        _model = State(initialValue: model)
        self.makeCaptureViewModel = makeCaptureViewModel
        self.makeResultViewModel = makeResultViewModel
    }

    var body: some View {
        @Bindable var model = model

        NavigationStack {
            content
                .navigationTitle("내 스캔")
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button("새 스캔") {
                            model.startNewScan()
                        }
                    }
                }
                .task {
                    await model.load()
                }
                .onChange(of: model.destination) { _, destination in
                    guard destination == nil else { return }
                    Task { await model.load() }
                }
                .navigationDestination(item: $model.destination) { destination in
                    switch destination {
                    case .capture:
                        CaptureScreen(
                            model: makeCaptureViewModel(),
                            makeResultViewModel: makeResultViewModel
                        )
                    case .result(let scanID):
                        ResultView(model: makeResultViewModel(scanID))
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
        case .empty:
            ContentUnavailableView {
                Label("저장된 스캔이 없습니다", systemImage: "square.stack.3d.up.slash")
            } description: {
                Text("새 스캔을 눌러 집 구조를 스캔하세요.")
            }
        case .failed:
            ContentUnavailableView {
                Label("스캔 목록을 읽을 수 없습니다", systemImage: "exclamationmark.triangle")
            } description: {
                Text("저장된 기록을 읽지 못했습니다. 잠시 뒤 다시 시도해 주세요.")
            } actions: {
                Button("다시 시도") {
                    Task { await model.load() }
                }
            }
        case .list:
            list
        }
    }

    private var list: some View {
        List {
            if model.unreadableCount > 0 {
                Label(
                    "읽을 수 없는 스캔 \(model.unreadableCount)개가 있습니다",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
            }

            ForEach(model.rows) { row in
                Button {
                    model.open(row)
                } label: {
                    rowSummary(row)
                }
            }
            .onDelete { offsets in
                Task { await model.delete(atOffsets: offsets) }
            }

            if model.deleteFailed {
                Text("스캔을 삭제하지 못했습니다")
                    .foregroundStyle(.red)
            }
        }
    }

    private func rowSummary(_ row: ScanListViewModel.Row) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(row.name)
                    .foregroundStyle(.primary)
                if row.isPartial {
                    Text("부분")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.orange.opacity(0.2), in: Capsule())
                        .foregroundStyle(.orange)
                }
            }
            Text("\(row.createdAt.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: Locale(identifier: "ko_KR")))) · 방 \(row.roomCount)개")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
