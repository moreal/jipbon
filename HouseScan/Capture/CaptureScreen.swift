import SwiftUI
import UIKit

struct CaptureScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var model: CaptureViewModel
    @State private var showsResult = false
    private let makeResultViewModel: @MainActor (UUID) -> ResultViewModel

    init(
        model: CaptureViewModel,
        makeResultViewModel: @escaping @MainActor (UUID) -> ResultViewModel
    ) {
        _model = State(initialValue: model)
        self.makeResultViewModel = makeResultViewModel
    }

    var body: some View {
        VStack(spacing: 0) {
            stage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            controls
        }
        .background(.black)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .task { await model.run() }
        .onChange(of: model.state) { _, state in
            guard state == .complete else { return }
            showsResult = true
        }
        .navigationDestination(isPresented: $showsResult) {
            ResultView(model: makeResultViewModel(model.scanID))
        }
    }

    @ViewBuilder
    private var stage: some View {
        switch model.state {
        case .unsupported:
            guidance(
                title: "이 기기에서는 스캔할 수 없습니다",
                message: "집 구조 스캔은 LiDAR 센서가 있는 iPhone이나 iPad에서만 동작합니다."
            )
        case .permissionDenied:
            guidance(
                title: "카메라 권한이 필요합니다",
                message: "설정에서 카메라 접근을 허용한 뒤 다시 시도해 주세요.",
                actionTitle: "설정 열기",
                action: openSettings
            )
        case .ready:
            ProgressView()
                .controlSize(.large)
                .tint(.white)
        case .scanning, .processingRoom, .betweenRooms, .trackingInterrupted, .merging, .complete:
            camera
        case .failed:
            guidance(
                title: "스캔을 이어갈 수 없습니다",
                message: "취소를 눌러 목록으로 돌아간 뒤 다시 스캔해 주세요."
            )
        }
    }

    private var camera: some View {
        ZStack(alignment: .top) {
            RoomCaptureContainer(camera: model.cameraView)
            VStack(spacing: 12) {
                if model.state == .trackingInterrupted {
                    Text(
                        """
                        카메라 위치를 잃었습니다. 이전 위치를 다시 인식하면 이어서 스캔합니다. \
                        이어갈 수 없으면 '전체 완료'로 완료된 방을 저장하거나 '취소'로 그만두세요.
                        """
                    )
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if model.isScanSupported {
                        MiniPlanCard(
                            livePlan: model.livePlan,
                            isDimmed: model.state == .trackingInterrupted,
                            side: miniPlanSide
                        )
                    }
                }
            }
            .padding()
        }
    }

    /// A phone gets a small card, an iPad a larger one. Both sit above the buttons.
    private var miniPlanSide: CGFloat {
        horizontalSizeClass == .regular ? 220 : 160
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Text("완료된 방 \(model.roomCount)개")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))

            HStack(spacing: 12) {
                Button("취소") {
                    Task {
                        await model.leave()
                        dismiss()
                    }
                }
                .buttonStyle(.bordered)
                .disabled(model.isBusy)

                Button("다음 방") {
                    Task { await model.nextRoom() }
                }
                .buttonStyle(.bordered)
                .disabled(model.isBusy || !model.canAddRoom)

                Button("전체 완료") {
                    Task { await model.finish() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isBusy || !model.canFinish)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
    }

    private func guidance(
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) -> some View {
        VStack(spacing: 16) {
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.callout)
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}
