#if canImport(AVFoundation)
import AVFoundation

import HouseApplication

/// Reports the camera permission the scan needs, through AVFoundation.
@MainActor
public struct AVCameraPermission: CameraPermission {
    public init() {}

    public var status: CameraPermissionStatus {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }

    public func requestAccess() async -> CameraPermissionStatus {
        _ = await AVCaptureDevice.requestAccess(for: .video)
        return status
    }
}
#endif
