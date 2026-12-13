import XCTest

@testable import HouseApplication
@testable import HouseDomain

@MainActor
final class ScanSessionTests: XCTestCase {
    func testUnsupportedDeviceNeverStartsScanner() async {
        let scanner = FakeRoomScanner(isSupported: false)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(scanner: scanner, permission: permission)

        await session.start()

        XCTAssertEqual(session.state, .unsupported)
        XCTAssertEqual(scanner.startCallCount, 0)
    }

    func testDeniedPermissionNeverStartsScanner() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .notDetermined, requestResult: .denied)
        let session = ScanSession(scanner: scanner, permission: permission)

        await session.start()

        XCTAssertEqual(session.state, .permissionDenied)
        XCTAssertEqual(permission.requestAccessCallCount, 1)
        XCTAssertEqual(scanner.startCallCount, 0)
    }

    func testRepeatedFinishAddsRoomOnce() async {
        let scanner = FakeRoomScanner(isSupported: true)
        let permission = FakeCameraPermission(status: .authorized)
        let session = ScanSession(scanner: scanner, permission: permission)

        await session.start()
        XCTAssertEqual(session.state, .scanning)

        await session.finishRoom()
        await session.finishRoom()

        XCTAssertEqual(session.rooms.count, 1)
        XCTAssertEqual(scanner.finishRoomCallCount, 1)
        XCTAssertEqual(session.state, .betweenRooms)
    }
}

