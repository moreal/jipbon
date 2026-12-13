public enum ScanState: Sendable, Equatable {
    case unsupported
    case permissionDenied
    case ready
    case scanning
    case processingRoom
    case betweenRooms
    case trackingInterrupted
    case merging
    case complete
    case failed
}

