import Foundation
@testable import HibiraChat
import XCTest

private let callJSON = #"{"id":"call1","app_id":"a","conversation_id":"c","started_by":"ann","video":true,"created_at":"t","participants":[{"user_id":"ann","joined_at":"t","seen_at":"t","tracks":[{"name":"mic","kind":"audio"}],"audio_muted":true}]}"#

final class CallsTests: XCTestCase {
    override func setUp() {
        StubProtocol.requests = []
        StubProtocol.handler = nil
    }

    func testStartsAndJoinsACall() async throws {
        StubProtocol.handler = { req in
            if req.path.hasSuffix("/join") {
                return (200, #"{"call":\#(callJSON),"ice_servers":[{"urls":["stun:stun.example:3478"]}],"heartbeat_seconds":20,"video":true}"#)
            }
            return (201, #"{"call":\#(callJSON),"created":true}"#)
        }
        let client = ChatClient(appId: "a", host: "https://chat.test", session: stubSession()) { jwt("ann") }
        let started = try await client.startCall("c", video: true)
        XCTAssertTrue(started.created)
        XCTAssertEqual(started.call.participants.first?.tracks.first?.name, "mic")
        XCTAssertEqual(started.call.participants.first?.audioMuted, true)
        let joined = try await client.joinCall("c", callId: "call1")
        XCTAssertEqual(joined.iceServers.first?.urls, ["stun:stun.example:3478"])
        XCTAssertEqual(joined.heartbeatSeconds, 20)
        XCTAssertEqual(StubProtocol.requests.map { "\($0.method) \($0.path)" },
                       ["POST /apps/a/chat/me/conversations/c/calls", "POST /apps/a/chat/me/conversations/c/calls/call1/join"])
        let body = try JSONDecoder().decode([String: JSONValue].self, from: StubProtocol.requests[0].body)
        XCTAssertEqual(body["video"], .bool(true))
    }

    func testSendsTrackRequests() async throws {
        StubProtocol.handler = { _ in
            (200, #"{"session_description":{"type":"offer","sdp":"x"},"requires_immediate_renegotiation":true,"tracks":[{"mid":"2","publisher":"bob","name":"cam"}]}"#)
        }
        let client = ChatClient(appId: "a", host: "https://chat.test", session: stubSession()) { jwt("ann") }
        let res = try await client.callTracks("c", callId: "call1", tracks: [.remote(publisher: "bob", name: "cam")])
        XCTAssertTrue(res.requiresImmediateRenegotiation)
        XCTAssertEqual(res.tracks.first?.mid, "2")
        let body = try JSONDecoder().decode([String: JSONValue].self, from: StubProtocol.requests[0].body)
        XCTAssertEqual(body["tracks"], .array([.object(["location": "remote", "name": "cam", "publisher": "bob"])]))
    }

    func testCallEventsGoToCallEvents() {
        let client = ChatClient(appId: "a", host: "https://chat.test", session: stubSession()) { jwt("bob") }
        var got: [ChatCallEvent] = []
        let sub = client.callEvents.sink { got.append($0) }
        XCTAssertTrue(client.handleEvent(name: "chat.call", data: #"{"conversation_id":"c","action":"started","user_id":"ann","call":\#(callJSON)}"#))
        XCTAssertEqual(got.first?.action, "started")
        XCTAssertEqual(got.first?.call.id, "call1")
        sub.cancel()
    }

    @MainActor
    func testIncomingCallRingsUntilAnswered() async throws {
        StubProtocol.handler = { _ in (200, #"{"messages":[],"last_seq":0}"#) }
        let client = ChatClient(appId: "a", host: "https://chat.test", session: stubSession()) { jwt("bob") }
        _ = try await client.currentUser()
        let model = IncomingCallModel(client: client)
        let call = try JSONDecoder().decode(ChatCall.self, from: Data(callJSON.utf8))
        model.apply(ChatCallEvent(action: "started", conversationId: "c", userId: "ann", call: call))
        XCTAssertEqual(model.ringing?.id, "call1")
        var joined = call
        joined.participants.append(ChatCallParticipant(userId: "bob"))
        model.apply(ChatCallEvent(action: "joined", conversationId: "c", userId: "bob", call: joined))
        XCTAssertNil(model.ringing)
    }
}
