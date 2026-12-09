import Combine
import Foundation
import HibiraChat
import WebRTC
#if canImport(UIKit)
import AVFoundation
#endif

/// An error while setting up a call's media.
public struct CallError: Error, LocalizedError, Sendable {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// The user in a voice or video call of a Hibira Chat API conversation.
///
/// The Chat API keeps who is in the call and relays every request to the
/// media servers; a session publishes the microphone and (with video) the
/// front camera, and receives the other participants' tracks as they come
/// and go. Show their video with ``remoteVideoTracks`` in an `RTCMTLVideoView`;
/// their audio plays by itself.
///
/// ```swift
/// let call = try await CallSession.start(client: chat, conversationId: "trip-1", video: true)
/// call.setMuted(true)
/// await call.leave()
/// ```
@MainActor
public final class CallSession: NSObject, ObservableObject {
    public let conversationId: String
    public let callId: String

    /// The call as last heard: its participants, their tracks and mute state.
    @Published public private(set) var call: ChatCall
    /// True once the call ended or the user left.
    @Published public private(set) var ended = false
    @Published public private(set) var audioMuted = false
    @Published public private(set) var videoMuted: Bool
    /// The other participants' video, by user ID.
    @Published public private(set) var remoteVideoTracks: [String: RTCVideoTrack] = [:]
    /// The other participants' audio, by user ID (it plays by itself).
    @Published public private(set) var remoteAudioTracks: [String: RTCAudioTrack] = [:]
    /// The camera, to show the user's own picture.
    public private(set) var localVideoTrack: RTCVideoTrack?
    public private(set) var localAudioTrack: RTCAudioTrack?

    /// The participants, the user included.
    public var participants: [ChatCallParticipant] { call.participants }

    static let factory: RTCPeerConnectionFactory = {
        _ = RTCInitializeSSL()
        return RTCPeerConnectionFactory(encoderFactory: RTCDefaultVideoEncoderFactory(),
                                        decoderFactory: RTCDefaultVideoDecoderFactory())
    }()

    private let client: ChatClient
    private let me: String
    private let iceServers: [ChatICEServer]
    private let heartbeat: Int
    private let wantAudio: Bool
    private let wantVideo: Bool
    private var pc: RTCPeerConnection?
    private var subscribed: [String: String] = [:] // "user/track" → mid
    private var byMid: [String: (user: String, name: String)] = [:]
    private var localMids: [String] = []
    private var tasks: [Task<Void, Never>] = []
    private var queue: Task<Void, Never>?
    private var pending = false
    #if canImport(UIKit)
    private var capturer: RTCCameraVideoCapturer?
    #endif
    private let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)

    private init(client: ChatClient, conversationId: String, joined: ChatCallJoin, me: String, audio: Bool, video: Bool) {
        self.client = client
        self.conversationId = conversationId
        self.callId = joined.call.id
        self.call = joined.call
        self.me = me
        self.iceServers = joined.iceServers
        self.heartbeat = max(5, joined.heartbeatSeconds)
        self.wantAudio = audio
        self.wantVideo = video
        self.videoMuted = !video
        super.init()
    }

    /// Joins a call (the user must be a member of the conversation) and
    /// publishes the microphone and, with video, the camera. `video` nil
    /// follows the call's own setting.
    public static func join(client: ChatClient, conversationId: String, callId: String,
                            video: Bool? = nil, audio: Bool = true) async throws -> CallSession {
        let me = try await client.currentUser()
        let joined = try await client.joinCall(conversationId, callId: callId)
        let s = CallSession(client: client, conversationId: conversationId, joined: joined, me: me,
                            audio: audio, video: (video ?? joined.call.video) && joined.video)
        do {
            try await s.begin()
        } catch {
            await s.leave()
            throw error
        }
        return s
    }

    /// Starts a call in a conversation (it rings the other members), or
    /// joins the one in progress.
    public static func start(client: ChatClient, conversationId: String, video: Bool = false,
                             metadata: [String: JSONValue]? = nil) async throws -> CallSession {
        let started = try await client.startCall(conversationId, video: video, metadata: metadata)
        return try await join(client: client, conversationId: conversationId, callId: started.call.id, video: video)
    }

    // MARK: Controls

    /// Mutes or unmutes the microphone, and shows it to the others.
    public func setMuted(_ muted: Bool) {
        audioMuted = muted
        localAudioTrack?.isEnabled = !muted
        Task { await self.sendState(audio: muted, video: nil) }
    }

    /// Turns the camera picture on or off, and shows it to the others.
    public func setCamera(_ on: Bool) {
        videoMuted = !on
        localVideoTrack?.isEnabled = on
        Task { await self.sendState(audio: nil, video: !on) }
    }

    /// Leaves the call; it ends when fewer than two are left.
    public func leave() async {
        guard !ended else { return }
        finish(nil)
        try? await client.leaveCall(conversationId, callId: callId)
    }

    // MARK: Setup

    private func begin() async throws {
        let config = RTCConfiguration()
        config.iceServers = iceServers.map { RTCIceServer(urlStrings: $0.urls, username: $0.username, credential: $0.credential) }
        config.bundlePolicy = .maxBundle
        config.sdpSemantics = .unifiedPlan
        guard let pc = CallSession.factory.peerConnection(with: config, constraints: constraints, delegate: nil) else {
            throw CallError("could not create a peer connection")
        }
        self.pc = pc
        try await publish(pc)
        try await subscribe(pc)
        listen()
    }

    private func publish(_ pc: RTCPeerConnection) async throws {
        var tracks: [(RTCMediaStreamTrack, String, String)] = []
        if wantAudio {
            let source = CallSession.factory.audioSource(with: constraints)
            let t = CallSession.factory.audioTrack(with: source, trackId: "mic")
            localAudioTrack = t
            tracks.append((t, "mic", "audio"))
        }
        #if canImport(UIKit)
        if wantVideo, let t = startCamera() {
            localVideoTrack = t
            tracks.append((t, "cam", "video"))
        }
        #endif
        guard !tracks.isEmpty else { return }
        let initSend = RTCRtpTransceiverInit()
        initSend.direction = .sendOnly
        var added: [(RTCRtpTransceiver, String, String)] = []
        for (track, name, kind) in tracks {
            guard let tr = pc.addTransceiver(with: track, init: initSend) else { throw CallError("could not add \(name)") }
            added.append((tr, name, kind))
        }
        let offer = try await makeOffer(pc)
        try await setLocal(pc, offer)
        let requests = added.map { ChatCallTrackRequest.local(mid: $0.0.mid, name: $0.1, kind: $0.2) }
        let answer = try await client.callTracks(conversationId, callId: callId,
                                                 offer: ChatSessionDescription(type: "offer", sdp: offer.sdp),
                                                 tracks: requests)
        guard let sd = answer.sessionDescription else { throw CallError("the media server sent no answer") }
        try await setRemote(pc, RTCSessionDescription(type: .answer, sdp: sd.sdp))
        localMids = added.map { $0.0.mid }
    }

    #if canImport(UIKit)
    private func startCamera() -> RTCVideoTrack? {
        let devices = RTCCameraVideoCapturer.captureDevices()
        guard let device = devices.first(where: { $0.position == .front }) ?? devices.first else { return nil }
        let source = CallSession.factory.videoSource()
        let capturer = RTCCameraVideoCapturer(delegate: source)
        let formats = RTCCameraVideoCapturer.supportedFormats(for: device)
        let format = formats.min(by: { a, b in
            let da = CMVideoFormatDescriptionGetDimensions(a.formatDescription)
            let db = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
            return abs(Int(da.width) - 1280) < abs(Int(db.width) - 1280)
        })
        guard let format = format else { return nil }
        let maxFps = format.videoSupportedFrameRateRanges.map { $0.maxFrameRate }.max() ?? 30
        capturer.startCapture(with: device, format: format, fps: Int(min(30, maxFps)))
        self.capturer = capturer
        return CallSession.factory.videoTrack(with: source, trackId: "cam")
    }
    #endif

    // MARK: Following the call

    private func listen() {
        let events = client.callEventStream()
        tasks.append(Task { [weak self] in
            for await e in events {
                guard let self = self else { return }
                guard e.call.id == self.callId else { continue }
                if e.action == "ended" || e.call.isEnded {
                    self.finish(e.call)
                    return
                }
                self.update(e.call)
            }
        })
        let seconds = UInt64(heartbeat)
        tasks.append(Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
                guard let self = self, !self.ended else { return }
                do {
                    if let c = try await self.client.callHeartbeat(self.conversationId, callId: self.callId) {
                        self.update(c)
                    }
                } catch let e as ChatError where e.status == 404 || e.status == 409 {
                    self.finish(nil)
                    return
                } catch {}
            }
        })
    }

    private func update(_ next: ChatCall) {
        guard next.id == callId, !ended else { return }
        call = next
        sync()
    }

    /// Runs one negotiation at a time: the media server takes one change at a time per connection.
    private func sync() {
        if queue != nil {
            pending = true
            return
        }
        queue = Task { [weak self] in
            guard let self = self else { return }
            repeat {
                self.pending = false
                guard let pc = self.pc, !self.ended else { break }
                await self.dropGone(pc)
                try? await self.subscribe(pc)
            } while self.pending
            self.queue = nil
        }
    }

    private func subscribe(_ pc: RTCPeerConnection) async throws {
        var want: [ChatCallTrackRequest] = []
        for p in call.participants where p.userId != me {
            for t in p.tracks where subscribed["\(p.userId)/\(t.name)"] == nil {
                want.append(.remote(publisher: p.userId, name: t.name))
            }
        }
        guard !want.isEmpty else { return }
        let res = try await client.callTracks(conversationId, callId: callId, tracks: want)
        for t in res.tracks {
            guard t.errorCode == nil, let mid = t.mid, let user = t.publisher, let name = t.name else { continue }
            subscribed["\(user)/\(name)"] = mid
            byMid[mid] = (user, name)
        }
        if res.requiresImmediateRenegotiation, let sd = res.sessionDescription {
            try await setRemote(pc, RTCSessionDescription(type: .offer, sdp: sd.sdp))
            let answer = try await makeAnswer(pc)
            try await setLocal(pc, answer)
            try await client.renegotiate(conversationId, callId: callId,
                                         answer: ChatSessionDescription(type: "answer", sdp: answer.sdp))
        }
        collectTracks(pc)
    }

    private func collectTracks(_ pc: RTCPeerConnection) {
        var video: [String: RTCVideoTrack] = [:]
        var audio: [String: RTCAudioTrack] = [:]
        for tr in pc.transceivers {
            guard let who = byMid[tr.mid] else { continue }
            if let v = tr.receiver.track as? RTCVideoTrack { video[who.user] = v }
            if let a = tr.receiver.track as? RTCAudioTrack { audio[who.user] = a }
        }
        remoteVideoTracks = video
        remoteAudioTracks = audio
    }

    private func dropGone(_ pc: RTCPeerConnection) async {
        var present: [String: Set<String>] = [:]
        for p in call.participants { present[p.userId] = Set(p.tracks.map { $0.name }) }
        var mids: [String] = []
        for (key, mid) in subscribed {
            let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            if present[parts[0]]?.contains(parts[1]) != true {
                mids.append(mid)
                subscribed[key] = nil
                byMid[mid] = nil
            }
        }
        guard !mids.isEmpty else { return }
        collectTracks(pc)
        try? await client.closeCallTracks(conversationId, callId: callId, mids: mids, force: true)
    }

    private func sendState(audio: Bool?, video: Bool?) async {
        guard !ended else { return }
        if let c = try? await client.callState(conversationId, callId: callId, audioMuted: audio, videoMuted: video) {
            update(c)
        }
    }

    private func finish(_ final: ChatCall?) {
        guard !ended else { return }
        ended = true
        if let f = final { call = f }
        tasks.forEach { $0.cancel() }
        tasks = []
        queue?.cancel()
        #if canImport(UIKit)
        capturer?.stopCapture()
        capturer = nil
        #endif
        localAudioTrack?.isEnabled = false
        localVideoTrack?.isEnabled = false
        pc?.close()
        pc = nil
        remoteVideoTracks = [:]
        remoteAudioTracks = [:]
    }

    // MARK: WebRTC helpers

    private func makeOffer(_ pc: RTCPeerConnection) async throws -> RTCSessionDescription {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<RTCSessionDescription, Error>) in
            pc.offer(for: constraints, completionHandler: { sdp, err in
                if let sdp = sdp { cont.resume(returning: sdp) } else { cont.resume(throwing: err ?? CallError("no offer")) }
            })
        }
    }

    private func makeAnswer(_ pc: RTCPeerConnection) async throws -> RTCSessionDescription {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<RTCSessionDescription, Error>) in
            pc.answer(for: constraints, completionHandler: { sdp, err in
                if let sdp = sdp { cont.resume(returning: sdp) } else { cont.resume(throwing: err ?? CallError("no answer")) }
            })
        }
    }

    private func setLocal(_ pc: RTCPeerConnection, _ sdp: RTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            pc.setLocalDescription(sdp, completionHandler: { err in
                if let err = err { cont.resume(throwing: err) } else { cont.resume() }
            })
        }
    }

    private func setRemote(_ pc: RTCPeerConnection, _ sdp: RTCSessionDescription) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            pc.setRemoteDescription(sdp, completionHandler: { err in
                if let err = err { cont.resume(throwing: err) } else { cont.resume() }
            })
        }
    }
}
