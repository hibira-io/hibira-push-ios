import Foundation

/// One in-app message as the push API sends it to a device.
public struct InAppMessage: Decodable, Equatable {
    public struct Trigger: Decodable, Equatable {
        /// `session_start` or `event`.
        public var type: String
        public var event: String?
        public var delaySeconds: Int?

        enum CodingKeys: String, CodingKey {
            case type, event
            case delaySeconds = "delay_seconds"
        }
    }

    public struct Frequency: Decodable, Equatable {
        /// `once`, `every_session` or `limited`.
        public var type: String
        public var max: Int?
        public var gapHours: Int?

        enum CodingKeys: String, CodingKey {
            case type, max
            case gapHours = "gap_hours"
        }
    }

    public struct Button: Decodable, Equatable {
        public var id: String
        public var label: String
        /// `url`, `deeplink`, `dismiss` or `tag`.
        public var action: String
        public var url: String?
        public var tagKey: String?
        public var tagValue: String?

        enum CodingKeys: String, CodingKey {
            case id, label, action, url
            case tagKey = "tag_key"
            case tagValue = "tag_value"
        }
    }

    public struct Content: Decodable, Equatable {
        /// `modal`, `banner_top`, `banner_bottom` or `fullscreen`.
        public var layout: String
        public var title: String?
        public var body: String?
        public var imageURL: String?
        public var buttons: [Button]?

        enum CodingKeys: String, CodingKey {
            case layout, title, body, buttons
            case imageURL = "image_url"
        }
    }

    public var id: String
    public var trigger: Trigger
    public var frequency: Frequency
    public var startAt: Date?
    public var endAt: Date?
    public var priority: Int
    public var content: Content

    enum CodingKeys: String, CodingKey {
        case id, trigger, frequency, priority, content
        case startAt = "start_at"
        case endAt = "end_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        trigger = (try? c.decode(Trigger.self, forKey: .trigger)) ?? Trigger(type: "session_start")
        frequency = (try? c.decode(Frequency.self, forKey: .frequency)) ?? Frequency(type: "once")
        priority = (try? c.decode(Int.self, forKey: .priority)) ?? 0
        content = try c.decode(Content.self, forKey: .content)
        startAt = InAppMessage.parseDate(try? c.decode(String.self, forKey: .startAt))
        endAt = InAppMessage.parseDate(try? c.decode(String.self, forKey: .endAt))
        if let url = content.imageURL, !url.lowercased().hasPrefix("https://") {
            content.imageURL = nil
        }
        if let b = content.buttons, b.count > 2 {
            content.buttons = Array(b.prefix(2))
        }
    }

    static func parseDate(_ s: String?) -> Date? {
        guard let s = s, !s.isEmpty else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    static func decodeList(_ data: Data) -> [InAppMessage] {
        struct Body: Decodable {
            var messages: [Lossy]?
        }
        struct Lossy: Decodable {
            var value: InAppMessage?
            init(from decoder: Decoder) throws { value = try? InAppMessage(from: decoder) }
        }
        guard let body = try? JSONDecoder().decode(Body.self, from: data) else { return [] }
        return (body.messages ?? []).compactMap { $0.value }
    }
}

/// How many times a message has been shown on this device.
struct InAppShown: Codable, Equatable {
    var count: Int
    var last: Date
}

/// Decides which in-app message may show, from schedule and frequency.
enum InAppRules {
    static func eligible(_ m: InAppMessage, shown: InAppShown?, shownThisSession: Bool, now: Date) -> Bool {
        if let start = m.startAt, start > now { return false }
        if let end = m.endAt, end <= now { return false }
        let count = shown?.count ?? 0
        let last = shown?.last ?? .distantPast
        switch m.frequency.type {
        case "every_session":
            return !shownThisSession
        case "limited":
            let gap = TimeInterval(m.frequency.gapHours ?? 0) * 3600
            return !shownThisSession && count < max(1, m.frequency.max ?? 1) && now.timeIntervalSince(last) >= gap
        default:
            return count == 0
        }
    }

    /// The message to show for a trigger: the highest priority that may show.
    static func pick(_ messages: [InAppMessage], matching: (InAppMessage) -> Bool,
                     shown: (String) -> InAppShown?, session: Set<String>, now: Date) -> InAppMessage? {
        var best: InAppMessage?
        for m in messages where matching(m) && eligible(m, shown: shown(m.id), shownThisSession: session.contains(m.id), now: now) {
            if best == nil || m.priority > best!.priority { best = m }
        }
        return best
    }

    private static let unsafeSchemes: Set<String> = ["javascript", "data", "file", "vbscript", "blob", "about"]

    static func safeLink(_ url: String?) -> URL? {
        guard let s = url, let u = URL(string: s), let scheme = u.scheme?.lowercased() else { return nil }
        return unsafeSchemes.contains(scheme) ? nil : u
    }

    static func closeLabel(_ locale: String) -> String {
        if locale.hasPrefix("zh-Hant") || locale.hasPrefix("zh-TW") || locale.hasPrefix("zh-HK") { return "關閉" }
        if locale.hasPrefix("zh") { return "关闭" }
        if locale.hasPrefix("ja") { return "閉じる" }
        if locale.hasPrefix("ko") { return "닫기" }
        if locale.hasPrefix("th") { return "ปิด" }
        if locale.hasPrefix("vi") { return "Đóng" }
        return "Close"
    }
}
