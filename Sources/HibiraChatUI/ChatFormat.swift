import Foundation
import HibiraChat

/// Formatting shared by the chat views, public so custom layouts read the
/// same way.
public enum ChatFormat {
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// A time as the API sends it (RFC 3339, any fraction digits), or nil.
    public static func date(_ s: String?) -> Date? {
        guard var s = s?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        // Keep at most 3 fraction digits: the formatter reads milliseconds.
        if let dot = s.firstIndex(of: ".") {
            let after = s.index(after: dot)
            let end = s[after...].firstIndex(where: { !$0.isNumber }) ?? s.endIndex
            if s.distance(from: after, to: end) > 3 {
                s = String(s[..<s.index(after, offsetBy: 3)]) + String(s[end...])
            }
        }
        return iso.date(from: s) ?? isoPlain.date(from: s)
    }

    private static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    /// "14:05".
    public static func clock(_ s: String?, calendar: Calendar = .current) -> String {
        guard let d = date(s) else { return "" }
        let c = calendar.dateComponents([.hour, .minute], from: d)
        return "\(pad(c.hour ?? 0)):\(pad(c.minute ?? 0))"
    }

    /// "14:05" today, "Yesterday", or a short date: a conversation list's time column.
    public static func listTime(_ s: String?, strings: ChatStrings, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let d = date(s) else { return "" }
        if calendar.isDate(d, inSameDayAs: now) { return clock(s, calendar: calendar) }
        if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(d, inSameDayAs: y) { return strings.yesterday }
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        let md = "\(c.month ?? 0)/\(c.day ?? 0)"
        return c.year == calendar.component(.year, from: now) ? md : "\(c.year ?? 0)/\(md)"
    }

    /// "Today", "Yesterday" or a date: a day separator between messages.
    public static func day(_ s: String?, strings: ChatStrings, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let d = date(s) else { return "" }
        if calendar.isDate(d, inSameDayAs: now) { return strings.today }
        if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(d, inSameDayAs: y) { return strings.yesterday }
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)/\(c.month ?? 0)/\(c.day ?? 0)"
    }

    /// Up to two initials of a name.
    public static func initials(_ name: String?) -> String {
        let words = (name ?? "").split(whereSeparator: { $0.isWhitespace })
        guard let first = words.first else { return "?" }
        if words.count == 1 { return String(first.prefix(2)).uppercased() }
        return (String(first.prefix(1)) + String(words[words.count - 1].prefix(1))).uppercased()
    }

    /// A colour index for a user, the same on every Hibira Chat UI kit.
    public static func colorIndex(_ key: String, count: Int) -> Int {
        var n: Int32 = 0
        for u in key.utf16 { n = n &* 31 &+ Int32(u) }
        return Int(n.magnitude % UInt32(count))
    }

    /// The one-line preview of a message in a conversation list.
    public static func preview(_ m: ChatMessage?, strings: ChatStrings, me: String,
                               displayName: (String) -> String = { $0 }, language: String? = nil) -> String {
        guard let m = m else { return "" }
        if m.isDeleted { return strings.deleted }
        var text = m.text(for: language).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if text.isEmpty, let a = m.attachments.first { text = "📎 " + (a.name.isEmpty ? strings.attachment : a.name) }
        guard !m.isSystem, let sender = m.sender else { return text }
        let who = sender == me ? strings.you : (m.name ?? displayName(sender))
        return "\(who): \(text)"
    }

    /// A conversation's name, or the other members' names.
    public static func title(_ c: ChatConversation, me: String, displayName: (String) -> String = { $0 }) -> String {
        if let n = c.name { return n }
        let others = c.members.map(\.userId).filter { $0 != me }.map(displayName).joined(separator: ", ")
        return others.isEmpty ? c.id : others
    }

    /// One row of a conversation's message list.
    public enum Row: Identifiable, Hashable {
        case day(id: String, label: String)
        case system(ChatMessage)
        /// `first` / `last`: the message starts / ends a run by the same sender.
        case message(ChatMessage, first: Bool, last: Bool)

        public var id: String {
            switch self {
            case .day(let id, _): return id
            case .system(let m): return "m-\(m.seq)"
            case .message(let m, _, _): return "m-\(m.seq)"
            }
        }
    }

    /// Rows oldest first: day separators, and each message marked as the
    /// first or last of a run by the same sender within `gapMinutes`.
    public static func rows(_ messages: [ChatMessage], strings: ChatStrings, gapMinutes: Double = 5,
                            now: Date = Date(), calendar: Calendar = .current) -> [Row] {
        func sameDay(_ a: ChatMessage?, _ b: ChatMessage?) -> Bool {
            guard let da = date(a?.createdAt), let db = date(b?.createdAt) else { return false }
            return calendar.isDate(da, inSameDayAs: db)
        }
        func joins(_ a: ChatMessage?, _ b: ChatMessage?) -> Bool {
            guard let a = a, let b = b, let s = a.sender, s == b.sender, !a.isSystem, !b.isSystem,
                  let da = date(a.createdAt), let db = date(b.createdAt) else { return false }
            return abs(db.timeIntervalSince(da)) < gapMinutes * 60 && calendar.isDate(da, inSameDayAs: db)
        }
        var out: [Row] = []
        for (i, m) in messages.enumerated() {
            let prev = i > 0 ? messages[i - 1] : nil
            let next = i + 1 < messages.count ? messages[i + 1] : nil
            if date(m.createdAt) != nil, prev == nil || !sameDay(prev, m) {
                out.append(.day(id: "day-\(m.seq)", label: day(m.createdAt, strings: strings, now: now, calendar: calendar)))
            }
            out.append(m.isSystem ? .system(m) : .message(m, first: !joins(prev, m), last: !joins(m, next)))
        }
        return out
    }

    /// The pinned bar's list after `loaded` changed: pins and unpins seen in
    /// loaded messages win; pins of messages not loaded stay. Newest pin first.
    public static func mergePins(_ pinned: [ChatMessage], _ loaded: [ChatMessage]) -> [ChatMessage] {
        let bySeq = Dictionary(loaded.map { ($0.seq, $0) }, uniquingKeysWith: { _, b in b })
        var out: [ChatMessage] = pinned.compactMap { p in
            guard let m = bySeq[p.seq] else { return p }
            return m.isPinned && !m.isDeleted ? m : nil
        }
        for m in loaded where m.isPinned && !m.isDeleted && !out.contains(where: { $0.seq == m.seq }) {
            out.append(m)
        }
        return out.sorted { ($0.pinnedAt ?? "") > ($1.pinnedAt ?? "") }
    }
}
