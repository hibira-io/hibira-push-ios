@testable import HibiraPush
import XCTest

class TrackTests: XCTestCase {
    func testEventNames() {
        XCTAssertTrue(Engage.validEventName("purchase"))
        XCTAssertTrue(Engage.validEventName("cart:checkout-1.2_x"))
        XCTAssertFalse(Engage.validEventName(""))
        XCTAssertFalse(Engage.validEventName("no spaces"))
        XCTAssertFalse(Engage.validEventName("é"))
        XCTAssertFalse(Engage.validEventName(String(repeating: "a", count: 65)))
    }

    func testBody() {
        let b = Engage.trackBody(device: "apns-1", name: "purchase")
        XCTAssertEqual(b["event"] as? String, "track")
        XCTAssertEqual(b["name"] as? String, "purchase")
        XCTAssertEqual(b["deviceId"] as? String, "apns-1")
    }
}
