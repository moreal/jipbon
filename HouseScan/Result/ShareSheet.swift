import SwiftUI
import UIKit

/// The system share sheet for one exported file or folder.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    let onFinish: @MainActor @Sendable () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: [url],
            applicationActivities: nil
        )
        let onFinish = onFinish
        controller.completionWithItemsHandler = { _, _, _, _ in
            Task { @MainActor in
                onFinish()
            }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
