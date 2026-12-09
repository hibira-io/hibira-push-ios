#if os(iOS) && canImport(ActivityKit)
@testable import HibiraPush
import XCTest

@available(iOS 16.1, *)
class LiveActivitiesTests: XCTestCase {
    func testHex() {
        XCTAssertEqual(HibiraLiveActivities.hex(Data([0x00, 0xab, 0x10, 0xff])), "00ab10ff")
    }

    func testPaths() {
        let start = HibiraLiveActivities.path("inst-1", "apns-1", type: "MatchAttributes", activityId: nil)
        XCTAssertTrue(start.hasSuffix("/device_api/v1/instances/inst-1/devices/apns/apns-1/live-activities/MatchAttributes"))
        let update = HibiraLiveActivities.path("inst-1", "apns-1", type: "MatchAttributes", activityId: "A1B2-C3")
        XCTAssertTrue(update.hasSuffix("/live-activities/MatchAttributes/A1B2-C3"))
    }
}
#endif
