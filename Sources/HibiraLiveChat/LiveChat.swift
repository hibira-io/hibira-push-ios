import Foundation

/// Hibira Live Chat inside your app: the workspace's chat, full screen, with
/// the same AI assistant, team inbox, business hours and look as on your
/// website. Add the app's bundle ID in Live Chat › Mobile apps first; each
/// app counts as one site of your plan.
///
/// ```swift
/// LiveChatView(LiveChatOptions(workspace: "ws_..."))         // SwiftUI
/// HibiraLiveChat.present(LiveChatOptions(workspace: "ws_..."), from: self) // UIKit
/// ```
public struct LiveChatOptions: Equatable, Sendable {
    /// The workspace ID (Live Chat › Widget).
    public var workspace: String
    /// The app's ID as listed in Live Chat › Mobile apps; the bundle ID by default.
    public var appID: String
    /// Your signed-in user, verified with a hash your server makes; nil for a guest.
    public var user: LiveChatUser?
    /// A guest's name and email, when the app knows them (not verified).
    public var name: String?
    public var email: String?
    /// The screen that opened the chat ("orders/42"); the team sees app://<bundle ID>/<screen>.
    public var screen: String?
    /// "sales" marks a new conversation as a sales inquiry.
    public var topic: String?
    /// The chat's language (BCP 47: "ja", "zh-TW"); the device's by default.
    public var language: String?
    /// A colour that wins over the workspace's ("#e5484d").
    public var color: String?
    /// Live Chat's address; change it only for a self-hosted Hibira.
    public var baseURL: URL

    public init(workspace: String,
                appID: String? = nil,
                user: LiveChatUser? = nil,
                name: String? = nil,
                email: String? = nil,
                screen: String? = nil,
                topic: String? = nil,
                language: String? = nil,
                color: String? = nil,
                baseURL: URL = URL(string: "https://api.hibira.io/live-chat")!) {
        self.workspace = workspace
        self.appID = appID ?? Bundle.main.bundleIdentifier ?? ""
        self.user = user
        self.name = name
        self.email = email
        self.screen = screen
        self.topic = topic
        self.language = language
        self.color = color
        self.baseURL = baseURL
    }
}

/// A signed-in user of your app. `hash` is HMAC-SHA256 of `id` with the
/// workspace's identity secret (Live Chat › Widget › Verified visitors),
/// made on your server, never in the app.
public struct LiveChatUser: Equatable, Sendable {
    public var id: String
    public var hash: String
    public var name: String?
    public var email: String?

    public init(id: String, hash: String, name: String? = nil, email: String? = nil) {
        self.id = id
        self.hash = hash
        self.name = name
        self.email = email
    }
}

/// What the chat tells the app.
public enum LiveChatEvent: Equatable, Sendable {
    /// The chat has loaded.
    case ready
    /// The visitor closed the chat.
    case close
    /// The team (or the AI assistant) wrote: `text` is the first 140 characters.
    case message(name: String, text: String)
}

public enum HibiraLiveChat {
    /// The page the web view loads: /w/app/<workspace>?app=<id>, with the
    /// visitor's details after "#", which never reach a server log.
    public static func url(_ o: LiveChatOptions) -> URL {
        var c = URLComponents(url: o.baseURL.appendingPathComponent("w/app/" + o.workspace), resolvingAgainstBaseURL: false)!
        var q = [URLQueryItem(name: "app", value: o.appID.lowercased())]
        if let l = o.language ?? Locale.preferredLanguages.first, !l.isEmpty {
            q.append(URLQueryItem(name: "lang", value: l))
        }
        c.queryItems = q
        var f: [(String, String)] = []
        if let u = o.user {
            f.append(("user_id", u.id))
            f.append(("user_hash", u.hash))
            if let n = u.name ?? o.name { f.append(("name", n)) }
            if let e = u.email ?? o.email { f.append(("email", e)) }
        } else {
            if let n = o.name { f.append(("name", n)) }
            if let e = o.email { f.append(("email", e)) }
        }
        if let s = o.screen { f.append(("screen", s)) }
        if let t = o.topic { f.append(("topic", t)) }
        if let col = o.color { f.append(("color", col)) }
        if !f.isEmpty {
            c.percentEncodedFragment = f.map { esc($0.0) + "=" + esc($0.1) }.joined(separator: "&")
        }
        return c.url!
    }

    /// The event in a message from the page's bridge, nil for anything else.
    public static func event(_ body: Any) -> LiveChatEvent? {
        var obj: [String: Any]?
        if let s = body as? String, let d = s.data(using: .utf8) {
            obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        } else {
            obj = body as? [String: Any]
        }
        switch obj?["type"] as? String {
        case "ready": return .ready
        case "close": return .close
        case "message": return .message(name: obj?["name"] as? String ?? "", text: obj?["text"] as? String ?? "")
        default: return nil
        }
    }

    /// Whether a link the chat opens stays in the web view (Live Chat's own
    /// page) or goes to the system (everything else: links in messages,
    /// files, the privacy policy).
    public static func staysInChat(_ url: URL, options o: LiveChatOptions) -> Bool {
        guard let host = url.host, host == o.baseURL.host, url.scheme == o.baseURL.scheme else {
            return url.scheme == "about" || url.scheme == "blob" || url.scheme == "data"
        }
        return url.path.hasPrefix(o.baseURL.path + "/w/app/")
    }

    private static let allowed: CharacterSet = {
        var s = CharacterSet.alphanumerics
        s.insert(charactersIn: "-._~")
        return s
    }()

    private static func esc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
}
