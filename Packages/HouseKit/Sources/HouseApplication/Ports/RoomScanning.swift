import HouseDomain

@MainActor
public protocol RoomScanning {
    var isSupported: Bool { get }
    var events: AsyncStream<ScannerEvent> { get }
    /// The room in progress and the camera pose while the scan runs.
    ///
    /// Finished rooms arrive through `finishRoom()`. The scene of the room in progress arrives
    /// here instead, on the same world space as the finished rooms, because the underlying AR
    /// session continues between rooms.
    var liveUpdates: AsyncStream<ScanLiveUpdate> { get }

    func start() async throws
    func finishRoom() async throws -> RoomCapture
    func merge(_ rooms: [RoomCapture]) async throws -> StructureCapture
    func cancel()
}
