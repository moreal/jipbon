import SwiftUI
import UIKit

/// Embeds the camera view that the scanner owns.
struct RoomCaptureContainer: UIViewRepresentable {
    let camera: UIView

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .black
        camera.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        camera.frame = container.bounds
        container.addSubview(camera)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        camera.frame = uiView.bounds
    }
}
