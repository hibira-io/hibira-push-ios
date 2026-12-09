import Combine
import Foundation

/// A track a call participant publishes (`mic`, `cam`, ...).
public struct ChatCallTrack: Codable, Hashable, Sendable {
    public var name: String
    /// "audio", "video" or "screen".
    public var kind: String

    public init(name: String, kind: String) {
        self.name = name
        self.kind = kind
    }
}

/// Someone in a call.
public struct ChatCallParticipant: Codable, Hashable, Identifiable, Sendable {
    public var userId: String
    public var joinedAt: String?
    public var seenAt: String?
    public var tracks: [ChatCallTrack]
    public var audioMuted: Bool
    public var videoMuted: Bool

    public var id: String { userId }

    enum CodingKeys: String, CodingKey {
        case tracks
        case userId = "user_id", joinedAt = "joined_at", seenAt = "seen_at"
        case audioMuted = "audio_muted", videoMuted = "video_muted"
    }

    public init(userId: String, joinedAt: String? = nil, seenAt: String? = nil, tracks: [ChatCallTrack] = [],
                audioMuted: Bool = false, videoMuted: Bool = false) {
        self.userId = userId
        self.joinedAt = joinedAt
        self.seenAt = seenAt
        self.tracks = tracks
        self.audioMuted = audioMuted
        self.videoMuted = videoMuted
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = try c.decode(String.self, forKey: .userId)
        joinedAt = try c.decodeIfPresent(String.self, forKey: .joinedAt)
        seenAt = try c.decodeIfPresent(String.self, forKey: .seenAt)
        tracks = try c.decodeIfPresent([ChatCallTrack].self, forKey: .tracks) ?? []
        audioMuted = try c.decodeIfPresent(Bool.self, forKey: .audioMuted) ?? false
        videoMuted = try c.decodeIfPresent(Bool.self, forKey: .videoMuted) ?? false
    }
}

/// A voice or video call in a conversation.
public struct ChatCall: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var conversationId: String
    public var startedBy: String
    public var video: Bool
    public var createdAt: String?
    public var answeredAt: String?
    public var participants: [ChatCallParticipant]
    public var declined: [String]
    public var metadata: [String: JSONValue]
    public var endedAt: String?
    /// "ended", "missed", "declined", "server" or "limit" once the call is over.
    public var endReason: String?

    public var isEnded: Bool { endedAt != nil }

    enum CodingKeys: String, CodingKey {
        case id, video, participants, declined, metadata
        case conversationId = "conversation_id", startedBy = "started_by", createdAt = "created_at"
        case answeredAt = "answered_at", endedAt = "ended_at", endReason = "end_reason"
    }

    public init(id: String, conversationId: String, startedBy: String, video: Bool = false,
                participants: [ChatCallParticipant] = [], declined: [String] = []) {
        self.id = id
        self.conversationId = conversationId
        self.startedBy = startedBy
        self.video = video
        self.participants = participants
        self.declined = declined
        self.metadata = [:]
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        conversationId = try c.decodeIfPresent(String.self, forKey: .conversationId) ?? ""
        startedBy = try c.decodeIfPresent(String.self, forKey: .startedBy) ?? ""
        video = try c.decodeIfPresent(Bool.self, forKey: .video) ?? false
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        answeredAt = try c.decodeIfPresent(String.self, forKey: .answeredAt)
        participants = try c.decodeIfPresent([ChatCallParticipant].self, forKey: .participants) ?? []
        declined = try c.decodeIfPresent([String].self, forKey: .declined) ?? []
        metadata = try c.decodeIfPresent([String: JSONValue].self, forKey: .metadata) ?? [:]
        endedAt = try c.decodeIfPresent(String.self, forKey: .endedAt).flatMap { $0.isEmpty ? nil : $0 }
        endReason = try c.decodeIfPresent(String.self, forKey: .endReason).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// True when `userId` is in the call now.
    public func has(_ userId: String) -> Bool { participants.contains { $0.userId == userId } }
}

/// A `chat.call` event: something changed in a call of one of the user's conversations.
public struct ChatCallEvent: Hashable, Sendable {
    /// "started", "joined", "left", "declined", "tracks", "state" or "ended".
    public var action: String
    public var conversationId: String
    /// Who joined, left, declined or changed, when the action is about one member.
    public var userId: String?
    public var call: ChatCall

    private struct Payload: Decodable {
        var action: String?
        var conversationId: String?
        var userId: String?
        var call: ChatCall?
        enum CodingKeys: String, CodingKey {
            case action, call
            case conversationId = "conversation_id", userId = "user_id"
        }
    }

    public init(action: String, conversationId: String, userId: String? = nil, call: ChatCall) {
        self.action = action
        self.conversationId = conversationId
        self.userId = userId
        self.call = call
    }

    /// Parses the data of a `chat.call` event.
    public init?(data: Data) {
        guard let p = try? JSONDecoder().decode(Payload.self, from: data), let call = p.call else { return nil }
        self.init(action: p.action ?? "", conversationId: p.conversationId ?? call.conversationId,
                  userId: p.userId, call: call)
    }
}

/// An SDP offer or answer, as the media servers exchange them.
public struct ChatSessionDescription: Codable, Hashable, Sendable {
    /// "offer" or "answer".
    public var type: String
    public var sdp: String

    public init(type: String, sdp: String) {
        self.type = type
        self.sdp = sdp
    }
}

/// A STUN or TURN server for the call's peer connection.
public struct ChatICEServer: Codable, Hashable, Sendable {
    public var urls: [String]
    public var username: String?
    public var credential: String?
}

/// The answer to ``ChatClient/joinCall(_:callId:)``.
public struct ChatCallJoin: Decodable, Sendable {
    public var call: ChatCall
    public var iceServers: [ChatICEServer]
    public var heartbeatSeconds: Int
    /// False when the app turned video off.
    public var video: Bool

    enum CodingKeys: String, CodingKey {
        case call, video
        case iceServers = "ice_servers", heartbeatSeconds = "heartbeat_seconds"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        call = try c.decode(ChatCall.self, forKey: .call)
        iceServers = try c.decodeIfPresent([ChatICEServer].self, forKey: .iceServers) ?? []
        heartbeatSeconds = try c.decodeIfPresent(Int.self, forKey: .heartbeatSeconds) ?? 20
        video = try c.decodeIfPresent(Bool.self, forKey: .video) ?? true
    }
}

/// A track to publish (`local`, with its transceiver mid) or to receive (`remote`, by publisher and name).
public struct ChatCallTrackRequest: Codable, Hashable, Sendable {
    public var location: String
    public var mid: String?
    public var name: String
    public var kind: String?
    public var publisher: String?

    public static func local(mid: String, name: String, kind: String) -> ChatCallTrackRequest {
        ChatCallTrackRequest(location: "local", mid: mid, name: name, kind: kind, publisher: nil)
    }

    public static func remote(publisher: String, name: String) -> ChatCallTrackRequest {
        ChatCallTrackRequest(location: "remote", mid: nil, name: name, kind: nil, publisher: publisher)
    }
}

/// The media servers' answer to a tracks request.
public struct ChatCallTracksAnswer: Decodable, Sendable {
    public struct Track: Decodable, Sendable {
        public var mid: String?
        public var name: String?
        public var publisher: String?
        public var errorCode: String?
        enum CodingKeys: String, CodingKey {
            case mid, name, publisher
            case errorCode = "error_code"
        }
    }

    public var sessionDescription: ChatSessionDescription?
    public var requiresImmediateRenegotiation: Bool
    public var tracks: [Track]

    enum CodingKeys: String, CodingKey {
        case tracks
        case sessionDescription = "session_description"
        case requiresImmediateRenegotiation = "requires_immediate_renegotiation"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionDescription = try c.decodeIfPresent(ChatSessionDescription.self, forKey: .sessionDescription)
        requiresImmediateRenegotiation = try c.decodeIfPresent(Bool.self, forKey: .requiresImmediateRenegotiation) ?? false
        tracks = try c.decodeIfPresent([Track].self, forKey: .tracks) ?? []
    }
}

extension ChatClient {
    private struct CallBox: Decodable { var call: ChatCall? }
    private struct StartAnswer: Decodable { var call: ChatCall; var created: Bool? }

    private func callPath(_ id: String, _ callId: String? = nil) -> String {
        "/conversations/\(ChatClient.segment(id))/calls" + (callId.map { "/\(ChatClient.segment($0))" } ?? "")
    }

    private func decodeCall<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw ChatError(status: 0, message: "unexpected answer: \(error)")
        }
    }

    private static func encode<T: Encodable>(_ value: T) -> JSONValue {
        (try? JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value))) ?? .null
    }

    /// Starts a call in a conversation (it rings the other members), or
    /// returns the one in progress. Join it next with ``joinCall(_:callId:)``,
    /// or with `CallSession` from the `HibiraCalls` library.
    public func startCall(_ id: String, video: Bool = false,
                          metadata: [String: JSONValue]? = nil) async throws -> (call: ChatCall, created: Bool) {
        var body: [String: JSONValue] = ["video": .bool(video)]
        if let metadata = metadata { body["metadata"] = .object(metadata) }
        let d = try decodeCall(StartAnswer.self, try await call("POST", callPath(id), body: body))
        return (d.call, d.created ?? false)
    }

    /// The conversation's call in progress, or nil.
    public func activeCall(_ id: String) async throws -> ChatCall? {
        try decodeCall(CallBox.self, try await call("GET", callPath(id))).call
    }

    /// Joins a call: the ICE servers for the peer connection and how often to send heartbeats.
    public func joinCall(_ id: String, callId: String) async throws -> ChatCallJoin {
        try decodeCall(ChatCallJoin.self, try await call("POST", callPath(id, callId) + "/join", body: [:]))
    }

    /// Declines a ringing call.
    public func declineCall(_ id: String, callId: String) async throws {
        _ = try await call("POST", callPath(id, callId) + "/decline", body: [:])
    }

    /// Leaves a call; it ends when fewer than two are left.
    public func leaveCall(_ id: String, callId: String) async throws {
        _ = try await call("POST", callPath(id, callId) + "/leave", body: [:])
    }

    /// Publishes local tracks (with an offer) or subscribes to other participants' tracks.
    public func callTracks(_ id: String, callId: String, offer: ChatSessionDescription? = nil,
                           tracks: [ChatCallTrackRequest]) async throws -> ChatCallTracksAnswer {
        var body: [String: JSONValue] = ["tracks": ChatClient.encode(tracks)]
        if let offer = offer { body["session_description"] = ChatClient.encode(offer) }
        return try decodeCall(ChatCallTracksAnswer.self, try await call("POST", callPath(id, callId) + "/tracks", body: body))
    }

    /// Stops tracks by transceiver mid.
    public func closeCallTracks(_ id: String, callId: String, mids: [String], force: Bool = true) async throws {
        _ = try await call("POST", callPath(id, callId) + "/tracks/close",
                           body: ["mids": .array(mids.map(JSONValue.string)), "force": .bool(force)])
    }

    /// Sends the answer to an offer the media servers made.
    public func renegotiate(_ id: String, callId: String, answer: ChatSessionDescription) async throws {
        _ = try await call("PUT", callPath(id, callId) + "/renegotiate",
                           body: ["session_description": ChatClient.encode(answer)])
    }

    /// Shows the user as muted or with the camera off to the others.
    @discardableResult
    public func callState(_ id: String, callId: String, audioMuted: Bool? = nil, videoMuted: Bool? = nil) async throws -> ChatCall? {
        var body: [String: JSONValue] = [:]
        if let a = audioMuted { body["audio_muted"] = .bool(a) }
        if let v = videoMuted { body["video_muted"] = .bool(v) }
        return try decodeCall(CallBox.self, try await call("PUT", callPath(id, callId) + "/state", body: body)).call
    }

    /// Keeps the user in the call; send it every `heartbeatSeconds`.
    @discardableResult
    public func callHeartbeat(_ id: String, callId: String) async throws -> ChatCall? {
        try decodeCall(CallBox.self, try await call("POST", callPath(id, callId) + "/heartbeat", body: [:])).call
    }

    /// The `chat.call` events from now on, as an async sequence.
    public func callEventStream() -> AsyncStream<ChatCallEvent> {
        AsyncStream { continuation in
            let sub = callEvents.sink { continuation.yield($0) }
            continuation.onTermination = { _ in sub.cancel() }
        }
    }
}
