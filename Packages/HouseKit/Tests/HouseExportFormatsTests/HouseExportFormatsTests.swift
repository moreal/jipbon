import XCTest

@testable import HouseExportFormats

final class HouseExportFormatsTests: XCTestCase {
    func testModulePlaceholderIsAvailable() {
        XCTAssertEqual(HouseExportFormatsModule.name, "HouseExportFormats")
    }
}

