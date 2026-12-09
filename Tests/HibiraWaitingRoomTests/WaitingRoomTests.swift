import Foundation
@testable import HibiraWaitingRoom
import XCTest

/// Answers the waiting room's HTTP calls from a handler, and records them.
final class RoomStub: URLProtocol {
    static var handler: ((String, String, [String: Any]) -> (Int, String))?
    static var calls: [(method: String, path: String, body: [String: Any])] = []
    static let lock = NSLock()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var data = request.httpBody ?? Data()
        if data.isEmpty, let stream = request.httpBodyStream {
            stream.open()
            var buf = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buf, maxLength: buf.count)
                if n <= 0 { break }
                data.append(buf, count: n)
            }
            stream.close()
        }
        let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let method = request.httpMethod ?? "GET"
        let path = request.url!.path
        RoomStub.lock.lock()
        RoomStub.calls.append((method, path, body))
        let handler = RoomStub.handler
        RoomStub.lock.unlock()
        let (status, text) = handler?(method, path, body) ?? (404, #"{"error":"not_found"}"#)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class MemoryStore: TicketStore {
    var items: [String: String] = [:]
    func load(_ key: String) -> String? { items[key] }
    func save(_ key: String, ticket: String?) { items[key] = ticket }
}

@MainActor
final class WaitingRoomTests: XCTestCase {
    private func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RoomStub.self]
        return URLSession(configuration: config)
    }

    private func room(code: String? = nil, store: TicketStore? = nil) -> WaitingRoom {
        let r = WaitingRoom(key: "key1", room: "drop", code: code, store: store,
                            host: "https://example.test", session: session())
        r.useSocket = false
        r.pollQuiet = 0
        return r
    }

    private func until(_ timeout: TimeInterval = 10, _ check: @escaping () -> Bool) async {
        let end = Date().addingTimeInterval(timeout)
        while !check() && Date() < end {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    nonisolated override func setUp() {
        RoomStub.calls = []
        RoomStub.handler = nil
    }

    func testWaitsInLineThenGetsThePass() async {
        var admitted = 2
        RoomStub.handler = { method, path, _ in
            switch (method, path) {
            case ("POST", "/waitroom/key1/drop/join"):
                return (201, #"{"ticket":"t1","number":3,"state":"open","admitted":2,"admit_per_minute":60}"#)
            case ("GET", "/waitroom/key1/drop"):
                admitted += 1
                return (200, #"{"state":"open","admitted":\#(admitted),"admit_per_minute":60}"#)
            case ("POST", "/waitroom/key1/drop/pass"):
                return (200, #"{"pass":"p1","expires_at":"2030-01-01T00:00:00Z"}"#)
            default:
                return (404, "{}")
            }
        }
        let store = MemoryStore()
        let r = room(store: store)
        r.start()
        await until { if case .waiting = r.state { return true }; return r.pass != nil }
        if case let .waiting(position, ahead, eta, _) = r.state {
            XCTAssertEqual(position, 1)
            XCTAssertEqual(ahead, 0)
            XCTAssertEqual(eta, 1.0 / 60.0)
            XCTAssertEqual(store.items["hibira-waitroom:key1:drop"], "t1")
        }
        await until { r.pass != nil }
        XCTAssertEqual(r.state, .turn(pass: "p1", expiresAt: "2030-01-01T00:00:00Z", priority: false))
        XCTAssertNil(store.items["hibira-waitroom:key1:drop"])
        var req = URLRequest(url: URL(string: "https://shop.test/api/buy")!)
        req.setValue("a=b", forHTTPHeaderField: "Cookie")
        r.authorize(&req)
        XCTAssertEqual(req.value(forHTTPHeaderField: "Cookie"), "a=b; hibira_wr_drop=p1")
        XCTAssertFalse(req.httpShouldHandleCookies)
        r.leave()
    }

    func testSkipCodeGoesStraightToTheFront() async {
        RoomStub.handler = { method, path, body in
            switch (method, path) {
            case ("POST", "/waitroom/key1/drop/join"):
                XCTAssertEqual(body["code"] as? String, "press2026")
                return (201, #"{"ticket":"t9","number":0,"priority":true,"state":"open","admitted":50}"#)
            case ("POST", "/waitroom/key1/drop/pass"):
                XCTAssertEqual(body["ticket"] as? String, "t9")
                return (200, #"{"pass":"p9"}"#)
            default:
                return (404, "{}")
            }
        }
        let r = room(code: "press2026")
        r.start()
        await until { r.pass != nil }
        XCTAssertEqual(r.state, .turn(pass: "p9", expiresAt: nil, priority: true))
        XCTAssertEqual(RoomStub.calls.filter { $0.method == "GET" }.count, 0)
    }

    func testInviteOnlyRoomRefusesWithoutACode() async {
        RoomStub.handler = { _, _, _ in
            (403, #"{"error":"code_required","message":"This line needs an access code."}"#)
        }
        let r = room()
        r.start()
        await until { if case .failed = r.state { return true }; return false }
        XCTAssertEqual(r.state, .failed(code: "code_required", message: "This line needs an access code.", httpStatus: 403))
        XCTAssertNil(r.pass)
    }

    func testWrongCodeInAnOpenRoomKeepsThePlace() async {
        RoomStub.handler = { method, path, _ in
            if method == "POST" && path.hasSuffix("/join") {
                return (201, #"{"ticket":"t2","number":40,"code_error":"bad_code","state":"open","admitted":10,"admit_per_minute":0}"#)
            }
            return (200, #"{"state":"open","admitted":10,"admit_per_minute":0}"#)
        }
        let r = room(code: "nope")
        r.start()
        await until { if case .waiting = r.state { return true }; return false }
        XCTAssertEqual(r.codeError, "bad_code")
        if case let .waiting(position, _, eta, _) = r.state {
            XCTAssertEqual(position, 30)
            XCTAssertNil(eta)
        } else {
            XCTFail("expected waiting, got \(r.state)")
        }
        r.leave()
    }

    func testClosedRoom() async {
        RoomStub.handler = { _, _, _ in
            (201, #"{"ticket":"t3","number":12,"state":"closed","admitted":5}"#)
        }
        let r = room()
        r.start()
        await until { r.state == .closed }
        XCTAssertEqual(r.state, .closed)
    }

    func testCookieHelpers() {
        XCTAssertEqual(WaitingRoom.cookieName(room: "drop"), "hibira_wr_drop")
        XCTAssertEqual(WaitingRoom.passCookie(room: "drop", pass: "p"), "hibira_wr_drop=p")
    }
}
