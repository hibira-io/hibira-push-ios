@testable import HibiraLiveChat
import XCTest

final class LiveChatTests: XCTestCase {
    func testURL() {
        let o = LiveChatOptions(workspace: "ws_sakura", appID: "Com.SakuraTea.Shop",
                                user: LiveChatUser(id: "u 42", hash: "abc", name: "Kei Tanaka", email: "kei@example.com"),
                                screen: "orders/42", topic: "sales", language: "ja", color: "#e5484d")
        let u = HibiraLiveChat.url(o).absoluteString
        XCTAssertEqual(u, "https://api.hibira.io/live-chat/w/app/ws_sakura?app=com.sakuratea.shop&lang=ja#user_id=u%2042&user_hash=abc&name=Kei%20Tanaka&email=kei%40example.com&screen=orders%2F42&topic=sales&color=%23e5484d")
    }

    func testGuestURL() {
        let o = LiveChatOptions(workspace: "ws_sakura", appID: "com.sakuratea.shop", name: "Kei", language: "en",
                                baseURL: URL(string: "https://chat.example.com")!)
        XCTAssertEqual(HibiraLiveChat.url(o).absoluteString, "https://chat.example.com/w/app/ws_sakura?app=com.sakuratea.shop&lang=en#name=Kei")
    }

    func testEvents() {
        XCTAssertEqual(HibiraLiveChat.event(#"{"type":"ready"}"#), .ready)
        XCTAssertEqual(HibiraLiveChat.event(#"{"type":"close"}"#), .close)
        XCTAssertEqual(HibiraLiveChat.event(#"{"type":"message","name":"Aya","text":"Hi"}"#), .message(name: "Aya", text: "Hi"))
        XCTAssertNil(HibiraLiveChat.event(#"{"type":"other"}"#))
        XCTAssertNil(HibiraLiveChat.event("nope"))
    }

    func testLinks() {
        let o = LiveChatOptions(workspace: "ws_sakura", appID: "com.sakuratea.shop")
        XCTAssertTrue(HibiraLiveChat.staysInChat(URL(string: "https://api.hibira.io/live-chat/w/app/ws_sakura?app=x")!, options: o))
        XCTAssertFalse(HibiraLiveChat.staysInChat(URL(string: "https://api.hibira.io/live-chat/w/f/abc/file.pdf")!, options: o))
        XCTAssertFalse(HibiraLiveChat.staysInChat(URL(string: "https://sakuratea.example/shipping")!, options: o))
    }
}
