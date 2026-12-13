import HouseDomain

@MainActor
public protocol RoomScanning {
    var isSupported: Bool { get }
    var events: AsyncStream<ScannerEvent> { get }

    func start() async throws
    func finishRoom() async throws -> RoomCapture
    func merge(_ rooms: [RoomCapture]) async throws -> StructureCapture
    func cancel()
}
