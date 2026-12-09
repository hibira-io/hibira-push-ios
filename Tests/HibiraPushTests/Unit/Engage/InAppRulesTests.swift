@testable import HibiraPush
import XCTest

class InAppRulesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func decode(_ json: String) -> [InAppMessage] {
        return InAppMessage.decodeList(json.data(using: .utf8)!)
    }

    func testDecodesWhatTheServerSends() {
        let list = decode("""
        {"messages":[{"id":"iam_1","trigger":{"type":"event","event":"checkout","delay_seconds":5},
        "frequency":{"type":"limited","max":3,"gap_hours":24},"start_at":"2026-12-09T05:00:00Z",
        "end_at":"2026-12-10T05:00:00.123+08:00","priority":10,
        "content":{"layout":"banner_bottom","title":"Hi","image_url":"http://x/a.png",
        "buttons":[{"id":"go","label":"Go","action":"deeplink","url":"shop://sale"},
        {"id":"b","label":"B","action":"dismiss"},{"id":"c","label":"C","action":"dismiss"}]}},
        {"id":"broken"},{"id":"iam_2","content":{"layout":"modal","body":"x"}}]}
        """)
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list[0].trigger.event, "checkout")
        XCTAssertEqual(list[0].startAt, Date(timeIntervalSince1970: 1_796_792_400))
        XCTAssertNotNil(list[0].endAt)
        XCTAssertNil(list[0].content.imageURL)
        XCTAssertEqual(list[0].content.buttons?.count, 2)
        XCTAssertEqual(list[1].trigger.type, "session_start")
        XCTAssertEqual(list[1].frequency.type, "once")
    }

    func testFrequencyAndSchedule() {
        let list = decode("""
        {"messages":[{"id":"once","content":{"layout":"modal","title":"a"}},
        {"id":"lim","frequency":{"type":"limited","max":2,"gap_hours":24},"content":{"layout":"modal","title":"a"}},
        {"id":"every","frequency":{"type":"every_session"},"content":{"layout":"modal","title":"a"}},
        {"id":"later","start_at":"2030-01-01T00:00:00Z","content":{"layout":"modal","title":"a"}}]}
        """)
        let once = list[0], lim = list[1], every = list[2], later = list[3]
        XCTAssertTrue(InAppRules.eligible(once, shown: nil, shownThisSession: false, now: now))
        XCTAssertFalse(InAppRules.eligible(once, shown: InAppShown(count: 1, last: now), shownThisSession: false, now: now))
        XCTAssertTrue(InAppRules.eligible(lim, shown: InAppShown(count: 1, last: now.addingTimeInterval(-25 * 3600)), shownThisSession: false, now: now))
        XCTAssertFalse(InAppRules.eligible(lim, shown: InAppShown(count: 1, last: now.addingTimeInterval(-3600)), shownThisSession: false, now: now))
        XCTAssertFalse(InAppRules.eligible(lim, shown: InAppShown(count: 2, last: .distantPast), shownThisSession: false, now: now))
        XCTAssertTrue(InAppRules.eligible(every, shown: InAppShown(count: 9, last: now), shownThisSession: false, now: now))
        XCTAssertFalse(InAppRules.eligible(every, shown: nil, shownThisSession: true, now: now))
        XCTAssertFalse(InAppRules.eligible(later, shown: nil, shownThisSession: false, now: now))
    }

    func testPicksTheHighestPriorityThatMayShow() {
        let list = decode("""
        {"messages":[{"id":"low","priority":1,"content":{"layout":"modal","title":"a"}},
        {"id":"high","priority":9,"content":{"layout":"modal","title":"a"}}]}
        """)
        let start: (InAppMessage) -> Bool = { $0.trigger.type == "session_start" }
        XCTAssertEqual(InAppRules.pick(list, matching: start, shown: { _ in nil }, session: [], now: now)?.id, "high")
        let shown: (String) -> InAppShown? = { $0 == "high" ? InAppShown(count: 1, last: self.now) : nil }
        XCTAssertEqual(InAppRules.pick(list, matching: start, shown: shown, session: [], now: now)?.id, "low")
    }

    func testLinksAndLabels() {
        XCTAssertNotNil(InAppRules.safeLink("shop://sale"))
        XCTAssertNil(InAppRules.safeLink("javascript:alert(1)"))
        XCTAssertNil(InAppRules.safeLink("file:///etc/hosts"))
        XCTAssertEqual(InAppRules.closeLabel("zh-Hant-TW"), "關閉")
        XCTAssertEqual(InAppRules.closeLabel("ja-JP"), "閉じる")
        XCTAssertEqual(InAppRules.closeLabel("en-US"), "Close")
    }
}
