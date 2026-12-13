public enum CameraPermissionStatus: Sendable, Equatable {
    case notDetermined
    case denied
    case authorized
}

@MainActor
public protocol CameraPermission {
    var status: CameraPermissionStatus { get }
    func requestAccess() async -> CameraPermissionStatus
}
