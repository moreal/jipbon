import Foundation
import HouseApplication
import HouseDomain

enum FakeScannerError: Error {
    case unavailable
}

@MainActor
final class FakeRoomScanner: RoomScanning {
    let isSupported: Bool
    let events: AsyncStream<ScannerEvent>

    private(set) var startCallCount = 0
    private(set) var finishRoomCallCount = 0

    init(isSupported: Bool = true) {
        self.isSupported = isSupported
        self.events = AsyncStream { continuation in
            continuation.finish()
        }
    }

    func start() async throws {
        startCallCount += 1
    }

    func finishRoom() async throws -> RoomCapture {
        finishRoomCallCount += 1
        let id = UUID()
        return RoomCapture(
            id: id,
            scene: ScannedScene(),
            raw: RawCapture(id: id, kind: .room, data: Data())
        )
    }

    func merge(_ rooms: [RoomCapture]) async throws -> StructureCapture {
        throw FakeScannerError.unavailable
    }

    func cancel() {}
}

@MainActor
final class FakeCameraPermission: CameraPermission {
    private(set) var status: CameraPermissionStatus
    private(set) var requestAccessCallCount = 0
    var requestResult: CameraPermissionStatus

    init(status: CameraPermissionStatus, requestResult: CameraPermissionStatus? = nil) {
        self.status = status
        self.requestResult = requestResult ?? status
    }

    func requestAccess() async -> CameraPermissionStatus {
        requestAccessCallCount += 1
        status = requestResult
        return requestResult
    }
}
