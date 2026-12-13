import HouseDomain

@MainActor
public final class ScanSession {
    public private(set) var state: ScanState = .ready
    public private(set) var rooms: [RoomCapture] = []
    public private(set) var structure: StructureCapture?

    private let scanner: any RoomScanning
    private let permission: any CameraPermission

    private var generation = 0
    private var processingTask: Task<Void, Never>?
    private var stateBeforeInterruption: ScanState?

    public init(scanner: any RoomScanning, permission: any CameraPermission) {
        self.scanner = scanner
        self.permission = permission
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
            state = .complete
        } catch {
            guard token == generation else {
                return
            }
            structure = nil
            state = .failed
        }
    }

    public func cancel() {
        scanner.cancel()
        generation += 1
        processingTask = nil
        stateBeforeInterruption = nil
        rooms = []
        structure = nil

        switch state {
        case .unsupported, .permissionDenied:
            break
        case .ready, .scanning, .processingRoom, .betweenRooms, .trackingInterrupted, .merging,
            .complete, .failed:
            state = .ready
        }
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

