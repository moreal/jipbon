#if canImport(RoomPlan)
import ARKit
import Foundation
import RoomPlan
import UIKit

import HouseApplication
import HouseDomain

/// Runs one scan session with RoomPlan. It owns one capture view and one AR session for the whole
/// session, so every room after the first is captured in the coordinate space of the first one.
@MainActor
public final class RoomPlanScanner: NSObject, RoomScanning {
    public var isSupported: Bool { RoomCaptureSession.isSupported }
    public var events: AsyncStream<ScannerEvent> { eventStream }
    public var liveUpdates: AsyncStream<ScanLiveUpdate> { liveStream }
    /// The camera preview and coaching overlay that the scan screen embeds.
    public var cameraView: UIView { captureView }

    private let eventStream: AsyncStream<ScannerEvent>
    private let eventContinuation: AsyncStream<ScannerEvent>.Continuation

    /// ARKit hands over a frame at display rate and RoomPlan hands over a room several times a
    /// second. The gates cut those rates before any work starts, so a delegate queue never waits
    /// on the main actor to learn whether its value is wanted.
    private nonisolated let poseGate = UpdateGate(interval: 0.1)
    private nonisolated let roomGate = UpdateGate(interval: 0.5)
    private nonisolated let liveStream: AsyncStream<ScanLiveUpdate>
    private nonisolated let liveContinuation: AsyncStream<ScanLiveUpdate>.Continuation

    private lazy var arSession = ARSession()
    private lazy var captureView = RoomCaptureView(
        frame: CGRect(x: 0, y: 0, width: 1, height: 1),
        arSession: arSession
    )
    private lazy var captureSession: RoomCaptureSession = {
        captureView.captureSession ?? RoomCaptureSession(arSession: arSession)
    }()
    private lazy var presentationBlocker = CaptureResultBlocker()

    private var pendingEnd: CheckedContinuation<CapturedRoomData, any Error>?
    private var capturedRooms: [CapturedRoom] = []
    private var isCapturing = false
    private var trackingIsInterrupted = false

    public override init() {
        let (stream, continuation) = AsyncStream.makeStream(of: ScannerEvent.self)
        let (liveStream, liveContinuation) = AsyncStream.makeStream(
            of: ScanLiveUpdate.self,
            bufferingPolicy: .bufferingNewest(4)
        )
        self.eventStream = stream
        self.eventContinuation = continuation
        self.liveStream = liveStream
        self.liveContinuation = liveContinuation
        super.init()
    }

    public func start() async throws {
        guard isSupported else {
            throw RoomPlanScannerError.unsupportedDevice
        }

        captureView.delegate = presentationBlocker
        captureSession.delegate = self
        if arSession.delegate == nil {
            arSession.delegate = self
        }
        isCapturing = true
        captureSession.run(configuration: RoomCaptureSession.Configuration())
    }

    public func finishRoom() async throws -> RoomCapture {
        let data = try await endCapture(pauseARSession: false)
        let room = try await RoomBuilder(options: []).capturedRoom(from: data)
        capturedRooms.append(room)
        return RoomCapture(
            id: room.identifier,
            scene: RoomPlanSceneMapper.map(room),
            raw: RawCapture(
                id: room.identifier,
                kind: .room,
                data: try JSONEncoder().encode(room)
            )
        )
    }

    public func merge(_ rooms: [RoomCapture]) async throws -> StructureCapture {
        var merging: [CapturedRoom] = []
        for room in rooms {
            merging.append(try capturedRoom(for: room))
        }

        let structure = try await StructureBuilder(options: []).capturedStructure(from: merging)
        return StructureCapture(
            id: structure.identifier,
            scene: RoomPlanSceneMapper.map(structure),
            raw: RawCapture(
                id: structure.identifier,
                kind: .structure,
                data: try JSONEncoder().encode(structure)
            )
        )
    }

    public func cancel() {
        let pending = pendingEnd
        pendingEnd = nil
        capturedRooms.removeAll()
        trackingIsInterrupted = false

        guard isCapturing else {
            pending?.resume(throwing: RoomPlanScannerError.captureCancelled)
            return
        }

        isCapturing = false
        captureSession.stop(pauseARSession: true)
        pending?.resume(throwing: RoomPlanScannerError.captureCancelled)
    }

    private func endCapture(pauseARSession: Bool) async throws -> CapturedRoomData {
        guard pendingEnd == nil else {
            throw RoomPlanScannerError.captureAlreadyEnding
        }

        return try await withCheckedThrowingContinuation { continuation in
            pendingEnd = continuation
            captureSession.stop(pauseARSession: pauseARSession)
        }
    }

    /// The captured room of an earlier room of this session, so a merge never depends on the raw
    /// JSON of the room it still holds in memory.
    private func capturedRoom(for room: RoomCapture) throws -> CapturedRoom {
        if let captured = capturedRooms.first(where: { $0.identifier == room.id }) {
            return captured
        }
        return try JSONDecoder().decode(CapturedRoom.self, from: room.raw.data)
    }

    private func end(_ data: CapturedRoomData, failed: Bool) {
        isCapturing = false
        guard let pending = pendingEnd else { return }
        pendingEnd = nil

        if failed {
            pending.resume(throwing: RoomPlanScannerError.captureEnded)
        } else {
            pending.resume(returning: data)
        }
    }

    private func updateTracking(interrupted: Bool) {
        guard interrupted != trackingIsInterrupted else { return }
        trackingIsInterrupted = interrupted
        eventContinuation.yield(interrupted ? .trackingInterrupted : .trackingRecovered)
    }
}

extension RoomPlanScanner: RoomCaptureSessionDelegate {
    public nonisolated func captureSession(
        _ session: RoomCaptureSession,
        didUpdate room: CapturedRoom
    ) {
        guard roomGate.accept(at: UpdateGate.now) else { return }
        liveContinuation.yield(.room(RoomPlanSceneMapper.map(room)))
    }

    public nonisolated func captureSession(
        _ session: RoomCaptureSession,
        didEndWith data: CapturedRoomData,
        error: (any Error)?
    ) {
        let failed = error != nil
        Task { @MainActor [weak self] in
            self?.end(data, failed: failed)
        }
    }
}

extension RoomPlanScanner: ARSessionDelegate {
    public nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard poseGate.accept(at: frame.timestamp) else { return }
        liveContinuation.yield(.pose(ScanAxisConvention.cameraPose(transform: frame.camera.transform)))
    }

    public nonisolated func session(
        _ session: ARSession,
        cameraDidChangeTrackingState camera: ARCamera
    ) {
        guard let interrupted = Self.trackingIsInterrupted(camera.trackingState) else { return }
        Task { @MainActor [weak self] in
            self?.updateTracking(interrupted: interrupted)
        }
    }

    private nonisolated static func trackingIsInterrupted(
        _ state: ARCamera.TrackingState
    ) -> Bool? {
        if case .normal = state { return false }
        if case .notAvailable = state { return nil }
        return true
    }
}

/// Limits how often a value from a delegate queue is handed on. It takes one short lock, which is
/// all a delegate callback may wait for.
final class UpdateGate: @unchecked Sendable {
    private let interval: TimeInterval
    private let lock = NSLock()
    private var lastAccepted: TimeInterval?

    init(interval: TimeInterval) {
        self.interval = interval
    }

    /// A clock that never jumps, so a pause of the device cannot swallow an update.
    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func accept(at time: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let lastAccepted, time - lastAccepted < interval {
            return false
        }
        lastAccepted = time
        return true
    }
}

/// Keeps RoomPlan from running its own post-processing, so a finished room is built in one place
/// only: from the end data the session delegate reports.
final class CaptureResultBlocker: NSObject, RoomCaptureViewDelegate {
    override init() {
        super.init()
    }

    func captureView(
        shouldPresent roomDataForProcessing: CapturedRoomData,
        error: (any Error)?
    ) -> Bool {
        false
    }

    func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {}

    func encode(with coder: NSCoder) {}

    init?(coder: NSCoder) {
        return nil
    }
}

public enum RoomPlanScannerError: Error, Sendable, Equatable {
    case unsupportedDevice
    case captureAlreadyEnding
    case captureEnded
    case captureCancelled
}
#endif
