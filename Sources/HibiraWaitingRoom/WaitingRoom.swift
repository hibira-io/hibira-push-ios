import Combine
import Foundation

/// The room's public status, as the waiting room broadcasts it.
public struct WaitingRoomStatus: Equatable, Sendable {
    public var state: String
    public var admitted: Int
    public var issued: Int
    public var waiting: Int
    public var admitPerMinute: Int
    public var startsAt: Date?
    public var maintenanceUntil: Date?
    public var notice: String?
    public var inviteOnly: Bool
    public var at: Int

    init?(_ m: [String: Any]) {
        guard let admitted = WaitingRoom.int(m["admitted"]) else { return nil }
        state = m["state"] as? String ?? "open"
        self.admitted = admitted
        issued = WaitingRoom.int(m["issued"]) ?? 0
        waiting = WaitingRoom.int(m["waiting"]) ?? 0
        admitPerMinute = WaitingRoom.int(m["admit_per_minute"]) ?? 0
        startsAt = WaitingRoom.date(m["starts_at"])
        maintenanceUntil = WaitingRoom.date(m["maintenance_until"])
        notice = m["notice"] as? String
        inviteOnly = m["invite_only"] as? Bool ?? false
        at = WaitingRoom.int(m["at"]) ?? 0
    }
}

/// Where the app is in the line.
public enum WaitingRoomState: Equatable, Sendable {
    case joining
    /// `position` 1 is next; `etaMinutes` is nil while paused, in maintenance or before the start time.
    case waiting(position: Int, ahead: Int, etaMinutes: Double?, status: WaitingRoomStatus)
    /// Arrived before a start-time draw: the place is dealt when the line starts.
    case draw
    /// The app's turn: send `pass` with ``WaitingRoom/passCookie(room:pass:)`` or ``WaitingRoom/authorize(_:)``.
    /// `priority`: an access code skipped the line.
    case turn(pass: String, expiresAt: String?, priority: Bool)
    case closed
    /// Refused: `code` is code_required, bad_code, code_expired, code_used_up, user_required, bad_user, not_found...
    case failed(code: String, message: String, httpStatus: Int)
}

/// Where a ``WaitingRoom`` keeps its ticket, so the app keeps its place after a restart.
public protocol TicketStore: AnyObject {
    func load(_ key: String) -> String?
    func save(_ key: String, ticket: String?)
}

/// Keeps the ticket in `UserDefaults`.
public final class UserDefaultsTicketStore: TicketStore {
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }
    public func load(_ key: String) -> String? { defaults.string(forKey: key) }
    public func save(_ key: String, ticket: String?) { defaults.set(ticket, forKey: key) }
}

/// Queues inside the app for a Hibira waiting room (hibira.io/guides/waiting-room)
/// before calling an API the room protects. It follows the line live over the
/// room's channel (falling back to polling), exchanges the ticket for a pass
/// on the app's turn, and keeps the ticket in `store`.
///
/// `key` is the app key (public). `code` is an access code or a signed invite:
/// it skips the line or opens an invite-only room. `user` is a user token your
/// server signs, for one-place-per-customer rooms.
@MainActor
public final class WaitingRoom: ObservableObject {
    public static let version = "1.4.0"
    public static let defaultHost = "https://ws.hibira.io"
    public static let defaultEdgeHost = "https://ws-edge.hibira.io"

    /// The cookie a waiting room gate reads the pass from.
    public nonisolated static func cookieName(room: String) -> String { "hibira_wr_\(room)" }

    /// The Cookie header value that carries `pass` to an API behind the room's gate.
    public nonisolated static func passCookie(room: String, pass: String) -> String { "\(cookieName(room: room))=\(pass)" }

    @Published public private(set) var state: WaitingRoomState = .joining
    /// Why the code sent along didn't count, when the room put the app in line anyway.
    @Published public private(set) var codeError: String?

    /// The pass once it's the app's turn.
    public var pass: String? {
        if case let .turn(p, _, _) = state { return p }
        return nil
    }

    public let room: String
    private let key: String
    private let code: String?
    private let user: String?
    private let store: TicketStore?
    private let base: String
    private let socketURL: URL?
    private let session: URLSession
    private let storeKey: String
    private var ticket: String?
    private var number = 0
    private var pending = false
    private var status: WaitingRoomStatus?
    private var stopped = false
    private var turn = false
    private var live = false
    private var last = Date.distantPast
    private var backoff: Double = 1
    private var redrawing = false
    private var socket: URLSessionWebSocketTask?
    private var tasks: [Task<Void, Never>] = []
    /// For tests: no socket, and quicker polls.
    var useSocket = true
    var pollQuiet: Double = 5

    public init(key: String, room: String, code: String? = nil, user: String? = nil, store: TicketStore? = nil,
                host: String = WaitingRoom.defaultHost, wsHost: String? = nil, session: URLSession = .shared) {
        self.key = key
        self.room = room
        self.code = code
        self.user = user
        self.store = store
        self.session = session
        var h = host
        while h.hasSuffix("/") { h.removeLast() }
        base = h + "/waitroom/" + WaitingRoom.segment(key) + "/" + WaitingRoom.segment(room)
        var w = wsHost ?? (host == WaitingRoom.defaultHost ? WaitingRoom.defaultEdgeHost : h)
        while w.hasSuffix("/") { w.removeLast() }
        if w.hasPrefix("http") { w = "ws" + w.dropFirst(4) }
        socketURL = URL(string: w + "/app/" + WaitingRoom.segment(key) + "?protocol=7&client=hibira-waitroom-swift&version=\(WaitingRoom.version)&flash=false")
        storeKey = "hibira-waitroom:\(key):\(room)"
    }

    /// Joins (or rejoins with the saved ticket) and follows the line.
    public func start() {
        ticket = store?.load(storeKey)
        tasks.append(Task { await self.join() })
        if useSocket { connect() }
        tasks.append(Task {
            while !self.stopped {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if self.stopped || self.turn || self.number == 0 || self.pending { continue }
                let quiet = self.live ? 25 : self.pollQuiet + Double.random(in: 0..<3)
                if Date().timeIntervalSince(self.last) > quiet {
                    self.last = Date()
                    await self.poll()
                }
            }
        })
    }

    /// Stops following the line (the place is kept until the ticket expires).
    public func leave() {
        stopped = true
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        for t in tasks { t.cancel() }
        tasks = []
    }

    /// Adds the pass to a request bound for an API behind the room's gate (no change before the app's turn).
    public func authorize(_ request: inout URLRequest) {
        guard let p = pass else { return }
        let cookie = WaitingRoom.passCookie(room: room, pass: p)
        if let existing = request.value(forHTTPHeaderField: "Cookie"), !existing.isEmpty {
            request.setValue(existing + "; " + cookie, forHTTPHeaderField: "Cookie")
        } else {
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        // Keep URLSession's own cookie storage from replacing the header.
        request.httpShouldHandleCookies = false
    }

    // MARK: - Protocol

    private func post(_ path: String, _ body: [String: Any]) async throws -> (Int, [String: Any]) {
        var req = URLRequest(url: URL(string: base + path)!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, res) = try await session.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return ((res as? HTTPURLResponse)?.statusCode ?? 0, json)
    }

    private func retry(_ f: @escaping @MainActor () async -> Void) async {
        let d = backoff + Double.random(in: 0..<backoff)
        backoff = min(backoff * 2, 30)
        try? await Task.sleep(nanoseconds: UInt64(d * 1_000_000_000))
        if !stopped && !Task.isCancelled { await f() }
    }

    private func join() async {
        if stopped { return }
        do {
            var body: [String: Any] = [:]
            if let t = ticket { body["ticket"] = t } else if let c = code, !c.isEmpty { body["code"] = c }
            if let u = user, !u.isEmpty { body["user"] = u }
            let (st, j) = try await post("/join", body)
            if stopped { return }
            switch st {
            case 200, 201:
                ticket = j["ticket"] as? String
                store?.save(storeKey, ticket: ticket)
                number = WaitingRoom.int(j["number"]) ?? 0
                pending = j["draw_pending"] as? Bool ?? false
                if let e = j["code_error"] as? String { codeError = e }
                backoff = 1
                if j["priority"] as? Bool == true {
                    status = WaitingRoomStatus(j)
                    await takeTurn(priority: true)
                } else {
                    await update(j)
                }
            case 409 where j["status"] is [String: Any]:
                await update(j["status"] as! [String: Any])
            case 401, 403, 404:
                state = .failed(code: j["error"] as? String ?? "not_found", message: j["message"] as? String ?? "", httpStatus: st)
                leave()
            default:
                throw URLError(.badServerResponse)
            }
        } catch {
            await retry { await self.join() }
        }
    }

    private func takeTurn(priority: Bool = false) async {
        if turn || stopped { return }
        turn = true
        do {
            let (st, j) = try await post("/pass", ["ticket": ticket ?? ""])
            if st == 200, let p = j["pass"] as? String {
                state = .turn(pass: p, expiresAt: j["expires_at"] as? String, priority: priority)
                ticket = nil
                store?.save(storeKey, ticket: nil)
                leave()
            } else if st == 403 {
                turn = false
                ticket = nil
                store?.save(storeKey, ticket: nil)
                await join()
            } else if st == 409, let s = j["status"] as? [String: Any] {
                turn = false
                if let n = WaitingRoom.int(j["number"]) {
                    number = n
                    pending = j["draw_pending"] as? Bool ?? false
                }
                await update(s)
            } else {
                throw URLError(.badServerResponse)
            }
        } catch {
            turn = false
            await retry { await self.takeTurn(priority: priority) }
        }
    }

    private func update(_ m: [String: Any]) async {
        guard let s = WaitingRoomStatus(m), !stopped, !turn else { return }
        if let prev = status, s.at > 0, prev.at > s.at { return }
        status = s
        last = Date()
        if s.state == "closed" && (number == 0 || number > s.admitted) {
            state = .closed
            leave()
            return
        }
        if number == 0 { return }
        if pending {
            state = .draw
            let started = s.startsAt.map { $0 <= Date() } ?? true
            if started && !redrawing {
                redrawing = true
                tasks.append(Task {
                    try? await Task.sleep(nanoseconds: UInt64(Double.random(in: 0.5..<8.5) * 1_000_000_000))
                    self.redrawing = false
                    await self.join()
                })
            }
            return
        }
        if number <= s.admitted {
            await takeTurn()
            return
        }
        let position = number - s.admitted
        let before = s.startsAt.map { $0 > Date() } ?? false
        let moving = s.state == "open" && s.admitPerMinute > 0 && !before
        state = .waiting(position: position, ahead: position - 1,
                         etaMinutes: moving ? Double(position) / Double(s.admitPerMinute) : nil, status: s)
    }

    private func poll() async {
        guard let url = URL(string: base),
              let got = try? await session.data(from: url),
              (got.1 as? HTTPURLResponse)?.statusCode == 200,
              let m = (try? JSONSerialization.jsonObject(with: got.0)) as? [String: Any] else { return }
        await update(m)
    }

    private func connect() {
        guard !stopped, let url = socketURL else { return }
        let task = session.webSocketTask(with: url)
        socket = task
        task.resume()
        receive(task)
    }

    private func receive(_ task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self = self, self.socket === task else { return }
                switch result {
                case let .success(.string(text)):
                    await self.handle(text, task)
                    self.receive(task)
                case .success:
                    self.receive(task)
                case .failure:
                    self.live = false
                    self.socket = nil
                    if !self.stopped {
                        self.tasks.append(Task {
                            try? await Task.sleep(nanoseconds: UInt64(Double.random(in: 15..<30) * 1_000_000_000))
                            self.connect()
                        })
                    }
                }
            }
        }
    }

    private func handle(_ text: String, _ task: URLSessionWebSocketTask) async {
        guard let f = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any],
              let event = f["event"] as? String else { return }
        switch event {
        case "pusher:connection_established":
            task.send(.string(#"{"event":"pusher:subscribe","data":{"channel":"cache-waitroom-\#(room)"}}"#)) { _ in }
        case "pusher_internal:subscription_succeeded":
            live = true
        case "pusher:ping":
            task.send(.string(#"{"event":"pusher:pong","data":{}}"#)) { _ in }
        case "hibira:waitroom-status":
            var m = f["data"] as? [String: Any]
            if m == nil, let s = f["data"] as? String {
                m = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any]
            }
            if let m = m { await update(m) }
        default:
            break
        }
    }

    // MARK: - Helpers

    nonisolated static func int(_ v: Any?) -> Int? {
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) }
        return nil
    }

    nonisolated static func date(_ v: Any?) -> Date? {
        guard let s = v as? String else { return nil }
        return ISO8601DateFormatter().date(from: s)
    }

    nonisolated static func segment(_ s: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/;?#%")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}
