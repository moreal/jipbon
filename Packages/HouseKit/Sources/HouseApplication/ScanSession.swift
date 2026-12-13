import HouseDomain

@MainActor
public final class ScanSession {
    public private(set) var state: ScanState = .ready
    public private(set) var rooms: [RoomCapture] = []

    private let scanner: any RoomScanning
    private let permission: any CameraPermission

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

    public func finishRoom() async {
        guard state == .scanning else {
            return
        }
        state = .processingRoom

        do {
            let room = try await scanner.finishRoom()
            if !rooms.contains(where: { $0.id == room.id }) {
                rooms.append(room)
            }
            state = .betweenRooms
        } catch {
            state = .failed
        }
    }

    public func cancel() {
        scanner.cancel()
        switch state {
        case .scanning, .processingRoom, .trackingInterrupted:
            state = .ready
        case .unsupported, .permissionDenied, .ready, .betweenRooms, .merging, .complete, .failed:
            break
        }
    }
}
