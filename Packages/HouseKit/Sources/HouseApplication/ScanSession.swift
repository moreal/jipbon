import Foundation
import HouseDomain

@MainActor
public final class ScanSession {
    public private(set) var state: ScanState = .ready {
        didSet {
            guard state != oldValue else { return }
            stateContinuation.yield(state)
        }
    }
    public private(set) var rooms: [RoomCapture] = []
    public private(set) var structure: StructureCapture?
    public private(set) var lastSaveError: (any Error)?
    public let scanID: UUID
    public private(set) var scanName = ""
    /// Every state this session moves to, so a screen can follow it without asking again.
    public var stateChanges: AsyncStream<ScanState> { stateStream }
    /// The plan of the scan while it runs. It holds nothing before the scanner reports a wall or a
    /// pose, and again after the scan is cancelled.
    public private(set) var livePlan = LiveFloorPlan()
    /// Every live plan this session publishes, so a screen can follow the camera without asking
    /// the scanner.
    public var livePlanChanges: AsyncStream<LiveFloorPlan> { livePlanStream }
    /// Whether this device can scan at all.
    public var isSupported: Bool { scanner.isSupported }

    private let scanner: any RoomScanning
    private let permission: any CameraPermission
    private let repository: any ScanRepository
    private let makeLivePlan: MakeLiveFloorPlan
    private let now: @Sendable () -> Date
    private let createdAt: Date
    private let stateStream: AsyncStream<ScanState>
    private let stateContinuation: AsyncStream<ScanState>.Continuation
    private let livePlanStream: AsyncStream<LiveFloorPlan>
    private let livePlanContinuation: AsyncStream<LiveFloorPlan>.Continuation

    private var hasSavedRecord = false
    private var savedRecordIsPartial = true
    private var generation = 0
    private var processingTask: Task<Void, Never>?
    private var stateBeforeInterruption: ScanState?
    private var roomInProgress: ScannedScene?
    private var latestPose: ScannerPose?

    public init(
        scanner: any RoomScanning,
        permission: any CameraPermission,
        repository: any ScanRepository,
        scanID: UUID = UUID(),
        makeLivePlan: MakeLiveFloorPlan = MakeLiveFloorPlan(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        let (stateStream, stateContinuation) = AsyncStream.makeStream(of: ScanState.self)
        let (livePlanStream, livePlanContinuation) = AsyncStream.makeStream(
            of: LiveFloorPlan.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        self.stateStream = stateStream
        self.stateContinuation = stateContinuation
        self.livePlanStream = livePlanStream
        self.livePlanContinuation = livePlanContinuation
        self.scanner = scanner
        self.permission = permission
        self.repository = repository
        self.makeLivePlan = makeLivePlan
        self.scanID = scanID
        self.now = now
        self.createdAt = now()
    }

    public func setScanName(_ name: String) async {
        scanName = name
        guard hasSavedRecord else {
            return
        }
        await checkpoint(isPartial: savedRecordIsPartial, with: structure)
    }

    public func start() async {
        guard scanner.isSupported else {
            state = .unsupported
            return
        }

        var status = permission.status
        if status == .notDetermined {
            status = await permission.requestAccess()
        }
        guard status == .authorized else {
            state = .permissionDenied
            return
        }

        do {
            try await scanner.start()
            state = .scanning
        } catch {
            state = .failed
        }
    }

    public func consumeEvents() async {
        for await event in scanner.events {
            await handle(event)
        }
    }

    /// Follows the room in progress and the camera pose while the scan runs.
    public func consumeLiveUpdates() async {
        for await update in scanner.liveUpdates {
            apply(update)
        }
    }

    func apply(_ update: ScanLiveUpdate) {
        switch update {
        case .room(let scene):
            roomInProgress = scene
            rebuildLivePlan()
        case .pose(let pose):
            latestPose = pose
            setLivePlan(livePlan.withPose(pose))
        }
    }

    /// Rebuilds the plan of the unfinished scan. It runs when a room changes rather than when the
    /// camera moves, because a pose never changes a wall.
    private func rebuildLivePlan() {
        setLivePlan(
            makeLivePlan.execute(
                finished: rooms,
                inProgress: roomInProgress,
                pose: latestPose,
                info: ScanSummary(
                    id: scanID,
                    name: scanName,
                    createdAt: createdAt,
                    modifiedAt: now(),
                    roomCount: rooms.count,
                    isPartial: true
                )
            )
        )
    }

    private func setLivePlan(_ plan: LiveFloorPlan) {
        guard plan != livePlan else { return }
        livePlan = plan
        livePlanContinuation.yield(plan)
    }

    func handle(_ event: ScannerEvent) async {
        switch event {
        case .trackingInterrupted:
            switch state {
            case .scanning, .betweenRooms:
                stateBeforeInterruption = state
                state = .trackingInterrupted
            case .unsupported, .permissionDenied, .ready, .processingRoom, .trackingInterrupted,
                .merging, .complete, .failed:
                break
            }
        case .trackingRecovered:
            guard state == .trackingInterrupted, let previous = stateBeforeInterruption else {
                return
            }
            stateBeforeInterruption = nil
            state = previous
        }
    }

    public func nextRoom() async {
        guard state == .betweenRooms else {
            return
        }

        let token = generation
        do {
            try await scanner.start()
            guard token == generation else {
                return
            }
            state = .scanning
        } catch {
            guard token == generation else {
                return
            }
            state = .failed
        }
    }

    public func finishRoom() async {
        guard state == .scanning else {
            return
        }

        await beginRoomProcessing().value
    }

    public func finishStructure() async {
        switch state {
        case .scanning:
            await finishRoom()
            guard state == .betweenRooms else {
                return
            }
        case .processingRoom:
            guard let pending = processingTask else {
                return
            }
            await pending.value
            guard state == .betweenRooms else {
                return
            }
        case .trackingInterrupted:
            stateBeforeInterruption = nil
            generation += 1
            scanner.cancel()
        case .betweenRooms:
            break
        case .unsupported, .permissionDenied, .ready, .merging, .complete, .failed:
            return
        }

        guard !rooms.isEmpty else {
            return
        }

        let token = generation
        state = .merging

        do {
            let merged = try await scanner.merge(rooms)
            guard token == generation else {
                return
            }
            structure = merged
            let saved = await checkpoint(isPartial: false, with: merged)
            guard token == generation else {
                return
            }
            state = saved ? .complete : .failed
        } catch {
            guard token == generation else {
                return
            }
            structure = nil
            state = .failed
        }
    }

    public func cancel() async {
        let savedScanID: UUID? = hasSavedRecord ? scanID : nil

        scanner.cancel()
        generation += 1
        processingTask = nil
        stateBeforeInterruption = nil
        rooms = []
        structure = nil
        roomInProgress = nil
        latestPose = nil
        hasSavedRecord = false
        savedRecordIsPartial = true
        setLivePlan(LiveFloorPlan())

        switch state {
        case .unsupported, .permissionDenied:
            break
        case .ready, .scanning, .processingRoom, .betweenRooms, .trackingInterrupted, .merging,
            .complete, .failed:
            state = .ready
        }

        guard let savedScanID else {
            return
        }

        do {
            try await repository.delete(id: savedScanID)
        } catch {
            lastSaveError = error
        }
    }

    @discardableResult
    private func checkpoint(isPartial: Bool, with merged: StructureCapture?) async -> Bool {
        let token = generation
        let record = ScanRecord(
            summary: ScanSummary(
                id: scanID,
                name: scanName,
                createdAt: createdAt,
                modifiedAt: now(),
                roomCount: rooms.count,
                isPartial: isPartial
            ),
            rooms: rooms,
            structure: merged
        )

        do {
            try await repository.save(record)
        } catch {
            lastSaveError = error
            return false
        }

        guard token == generation else {
            try? await repository.delete(id: scanID)
            return false
        }

        hasSavedRecord = true
        savedRecordIsPartial = isPartial
        lastSaveError = nil
        return true
    }

    private func beginRoomProcessing() -> Task<Void, Never> {
        state = .processingRoom
        let token = generation

        let task = Task { @MainActor in
            defer {
                if token == generation {
                    processingTask = nil
                }
            }

            do {
                let room = try await scanner.finishRoom()
                guard token == generation else {
                    return
                }
                if !rooms.contains(where: { $0.id == room.id }) {
                    rooms.append(room)
                }
                roomInProgress = nil
                rebuildLivePlan()
                await checkpoint(isPartial: true, with: nil)
                guard token == generation else {
                    return
                }
                state = .betweenRooms
            } catch {
                guard token == generation else {
                    return
                }
                state = .failed
            }
        }

        processingTask = task
        return task
    }
}
