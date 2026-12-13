import SwiftUI

/// Stands in for the result screen until it exists: it shows what was just saved.
struct ResultPlaceholderView: View {
    let scanName: String
    let roomCount: Int

    var body: some View {
        ContentUnavailableView {
            Label("스캔을 저장했습니다", systemImage: "checkmark.seal")
        } description: {
            Text("\(scanName)\n방 \(roomCount)개")
        }
        .navigationTitle("결과")
        .navigationBarTitleDisplayMode(.inline)
    }
}
