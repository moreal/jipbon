import Foundation
import HouseApplication
import HouseDomain

enum FakeScannerError: Error {
    case unavailable
}

@MainActor
final class TestGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func open() {
        isOpen = true
        let pending = waiters
        waiters = []
        for waiter in pending {
            waiter.resume()
        }
    }

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

@MainActor
final class FakeRoomScanner: RoomScanning {
    let isSupported: Bool
    let events: AsyncStream<ScannerEvent>

    var mergeFails = false
    private var holdFinishRoom = false

    private(set) var calls: [String] = []
    private(set) var startCallCount = 0
    private(set) var finishRoomCallCount = 0
    private(set) var mergeCallCount = 0
    private(set) var cancelCallCount = 0
    private(set) var mergedRoomIDs: [[UUID]] = []

    private let eventContinuation: AsyncStream<ScannerEvent>.Continuation
    private var finishRoomEntered = TestGate()
    private var finishRoomRelease = TestGate()

    init(isSupported: Bool = true) {
        self.isSupported = isSupported
        let (stream, continuation) = AsyncStream<ScannerEvent>.makeStream()
        self.events = stream
        self.eventContinuation = continuation
    }

    func start() async throws {
        calls.append("start")
        startCallCount += 1
    }

    func finishRoom() async throws -> RoomCapture {
        calls.append("finishRoom")
        finishRoomCallCount += 1
        finishRoomEntered.open()

        if holdFinishRoom {
            holdFinishRoom = false
            await finishRoomRelease.wait()
        }

        calls.append("roomReady")
        let id = UUID()
        return RoomCapture(
            id: id,
            scene: ScannedScene(),
            raw: RawCapture(id: id, kind: .room, data: Data())
        )
    }

    func merge(_ rooms: [RoomCapture]) async throws -> StructureCapture {
        calls.append("merge")
        mergeCallCount += 1
        mergedRoomIDs.append(rooms.map(\.id))

        if mergeFails {
            throw FakeScannerError.unavailable
        }

        let id = UUID()
        return StructureCapture(
            id: id,
            scene: ScannedScene(),
            raw: RawCapture(id: id, kind: .structure, data: Data())
        )
    }

    func cancel() {
        calls.append("cancel")
        cancelCallCount += 1
    }

    func emit(_ event: ScannerEvent) {
        eventContinuation.yield(event)
    }

    func finishEvents() {
        eventContinuation.finish()
    }

    func holdNextFinishRoom() {
        holdFinishRoom = true
        finishRoomEntered = TestGate()
        finishRoomRelease = TestGate()
    }

    func waitUntilFinishRoomSuspends() async {
        await finishRoomEntered.wait()
    }

    func releaseFinishRoom() {
        finishRoomRelease.open()
    }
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

