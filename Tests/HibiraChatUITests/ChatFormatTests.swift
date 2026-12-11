import Foundation
import HibiraChat
@testable import HibiraChatUI
import XCTest

final class ChatFormatTests: XCTestCase {
    var utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    func at(_ min: Int) -> String { String(format: "2026-12-09T04:%02d:00.123456789Z", min) }
    func msg(_ seq: Int, _ sender: String?, _ text: String, min: Int? = nil) -> ChatMessage {
        ChatMessage(id: "id\(seq)", seq: seq, sender: sender, text: text, createdAt: at(min ?? seq))
    }

    func testEveryLanguageHasEveryString() {
        for (lang, s) in ChatStrings.all {
            for child in Mirror(reflecting: s).children {
                XCTAssertFalse((child.value as? String ?? "").isEmpty, "\(lang).\(child.label ?? "")")
            }
        }
        XCTAssertEqual(ChatStrings.forLocale("zh-Hant-HK").send, "傳送")
        XCTAssertEqual(ChatStrings.forLocale("zh").send, "发送")
        XCTAssertEqual(ChatStrings.forLocale("ja-JP").send, "送信")
        XCTAssertEqual(ChatStrings.forLocale("de").send, "Send")
        let tw = ChatStrings.traditionalChinese
        XCTAssertEqual(tw.format(tw.typingOne, ["name": "Ann"]), "Ann 正在輸入…")
    }

    func testParsesApiTimes() {
        XCTAssertEqual(ChatFormat.date("2026-12-09T04:05:03.123456Z")?.timeIntervalSince1970 ?? 0, 1796789103.123, accuracy: 0.001)
        XCTAssertEqual(ChatFormat.date("2026-12-09T04:05:03Z"), ChatFormat.date("2026-12-09T12:05:03+08:00"))
        XCTAssertNil(ChatFormat.date("nope"))
        XCTAssertEqual(ChatFormat.clock("2026-12-09T04:05:03Z", calendar: utc), "04:05")
    }

    func testListTimes() {
        let now = ChatFormat.date("2026-12-09T15:00:00Z")!
        let s = ChatStrings.english
        XCTAssertEqual(ChatFormat.listTime("2026-12-09T09:05:00Z", strings: s, now: now, calendar: utc), "09:05")
        XCTAssertEqual(ChatFormat.listTime("2026-12-08T09:05:00Z", strings: s, now: now, calendar: utc), "Yesterday")
        XCTAssertEqual(ChatFormat.listTime("2026-11-02T09:05:00Z", strings: s, now: now, calendar: utc), "11/2")
        XCTAssertEqual(ChatFormat.listTime("2025-11-02T09:05:00Z", strings: s, now: now, calendar: utc), "2025/11/2")
    }

    func testInitialsTitlesPreviews() {
        XCTAssertEqual(ChatFormat.initials("Ann Lee"), "AL")
        XCTAssertEqual(ChatFormat.initials("bob"), "BO")
        XCTAssertEqual(ChatFormat.initials(""), "?")
        let names = ["bob": "Bob", "cy": "Cy"]
        let c = ChatConversation(id: "c", members: [ChatMember(userId: "ann"), ChatMember(userId: "bob"), ChatMember(userId: "cy")])
        XCTAssertEqual(ChatFormat.title(c, me: "ann") { names[$0] ?? $0 }, "Bob, Cy")
        var named = c
        named.name = "Trip"
        XCTAssertEqual(ChatFormat.title(named, me: "ann"), "Trip")
        let s = ChatStrings.english
        XCTAssertEqual(ChatFormat.preview(msg(1, "ann", "hi\nthere"), strings: s, me: "ann"), "You: hi there")
        var file = msg(2, "bob", "")
        file.attachments = [ChatAttachment(id: "f", name: "a.png", contentType: "image/png")]
        XCTAssertEqual(ChatFormat.preview(file, strings: s, me: "ann", displayName: { names[$0] ?? $0 }), "Bob: 📎 a.png")
        var gone = msg(3, "bob", "x")
        gone.deletedAt = at(4)
        XCTAssertEqual(ChatFormat.preview(gone, strings: s, me: "ann"), s.deleted)
        var sys = msg(4, nil, "Bob joined")
        sys.kind = "system"
        XCTAssertEqual(ChatFormat.preview(sys, strings: s, me: "ann"), "Bob joined")
    }

    func testRowsWithDaysAndRuns() {
        let ms = [msg(1, "bob", "a", min: 0), msg(2, "bob", "b", min: 1), msg(3, "ann", "c", min: 2), msg(4, "bob", "d", min: 30)]
        let rows = ChatFormat.rows(ms, strings: .english, now: ChatFormat.date(at(40))!, calendar: utc)
        XCTAssertEqual(rows.map(\.id), ["day-1", "m-1", "m-2", "m-3", "m-4"])
        guard case .day(_, let label) = rows[0] else { return XCTFail() }
        XCTAssertEqual(label, "Today")
        func runs(_ i: Int) -> [Bool] {
            if case .message(_, let f, let l) = rows[i] { return [f, l] }
            return []
        }
        XCTAssertEqual(runs(1), [true, false])
        XCTAssertEqual(runs(2), [false, true])
        XCTAssertEqual(runs(4), [true, true])
    }

    func testAvatarColourMatchesTheOtherKits() {
        // Same 32-bit hash (n * 31 + UTF-16 unit) as Kotlin, Dart and JS.
        var n: Int32 = 0
        for u in "ann".utf16 { n = n &* 31 &+ Int32(u) }
        XCTAssertEqual(ChatFormat.colorIndex("ann", count: 8), Int(abs(n)) % 8)
    }

    func testMergePinsFollowsLoadedMessages() {
        var a = msg(1, "ann", "a"); a.pinnedAt = "2026-12-09T01:00:00Z"
        var b = msg(2, "bob", "b"); b.pinnedAt = "2026-12-09T02:00:00Z"
        let old = msg(9, "ann", "not loaded")
        var oldPinned = old; oldPinned.pinnedAt = "2026-12-08T00:00:00Z"
        // b newly pinned, a unpinned, 9 not loaded keeps its pin.
        var aUnpinned = a; aUnpinned.pinnedAt = nil
        let merged = ChatFormat.mergePins([a, oldPinned], [aUnpinned, b])
        XCTAssertEqual(merged.map(\.seq), [2, 9])
    }
}
