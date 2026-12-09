import Foundation
#if os(iOS)
import UIKit
#endif

/// Device data for segments: tags, and a session report each time the app
/// comes to the foreground after 30 minutes or more away (last active,
/// session count, language and app version). Hibira extensions to the
/// Beams device API.
enum Engage {
    static let sessionGap: TimeInterval = 30 * 60
    private static let queue = DispatchQueue(label: "io.hibira.push.engage")
    private static var installed = Set<String>()
    private static var listeners: [(String, Bool) -> Void] = []
    private static var backgroundAt: Date?
    private static var sessionStarted = false
    private static var observers: [NSObjectProtocol] = []

    static func enc(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    static func deviceId(_ instanceId: String) -> String? {
        let store = InstanceDeviceStateStore(instanceId)
        return InstanceDeviceStateStore.synchronize { store.getDeviceId() }
    }

    static var locale: String {
        return Locale.preferredLanguages.first ?? Locale.current.identifier.replacingOccurrences(of: "_", with: "-")
    }

    static var appVersion: String? {
        return Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// Starts session tracking for an instance (idempotent). listener runs on
    /// the main thread at each foreground: true when it starts a new session.
    static func install(_ instanceId: String, listener: ((String, Bool) -> Void)? = nil) {
        DispatchQueue.main.async {
            if let l = listener { listeners.append(l) }
            if installed.contains(instanceId) {
                if let l = listener, sessionStarted { l(instanceId, true) }
                return
            }
            installed.insert(instanceId)
            #if os(iOS)
            if observers.isEmpty {
                let nc = NotificationCenter.default
                observers.append(nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
                    foreground()
                })
                observers.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
                    backgroundAt = Date()
                })
            }
            if UIApplication.shared.applicationState != .background {
                foregroundFor(instanceId, isNew: !sessionStarted || isNewSession())
            }
            #else
            foregroundFor(instanceId, isNew: true)
            #endif
        }
    }

    private static func isNewSession() -> Bool {
        guard let at = backgroundAt else { return false }
        return Date().timeIntervalSince(at) >= sessionGap
    }

    private static func foreground() {
        let isNew = !sessionStarted || isNewSession()
        for inst in installed {
            foregroundFor(inst, isNew: isNew)
        }
    }

    private static func foregroundFor(_ instanceId: String, isNew: Bool) {
        sessionStarted = true
        if isNew { reportSession(instanceId) }
        for l in listeners { l(instanceId, isNew) }
    }

    static func reportSession(_ instanceId: String) {
        guard let device = deviceId(instanceId) else { return }
        var body: [String: Any] = ["event": "session", "deviceId": device, "locale": locale]
        if let v = appVersion { body["appVersion"] = v }
        report(instanceId, body)
    }

    private static let eventChars = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.:-")

    /// Whether `name` can name a journey event: 1 to 64 letters, digits, `_ . : -`.
    static func validEventName(_ name: String) -> Bool {
        return !name.isEmpty && name.count <= 64 && name.unicodeScalars.allSatisfy { eventChars.contains($0) }
    }

    /// The report body for a journey event.
    static func trackBody(device: String, name: String) -> [String: Any] {
        return ["event": "track", "name": name, "deviceId": device]
    }

    /// Reports an event that can start a journey; false when the name is
    /// invalid or the device is not registered yet.
    @discardableResult
    static func track(_ instanceId: String, _ name: String) -> Bool {
        guard validEventName(name), let device = deviceId(instanceId) else { return false }
        report(instanceId, trackBody(device: device, name: name))
        return true
    }

    static func report(_ instanceId: String, _ body: [String: Any]) {
        guard let url = URL(string: "\(Endpoint.current)/reporting_api/v2/instances/\(enc(instanceId))/events") else { return }
        send("POST", url, body) { _, _ in }
    }

    static func setTags(_ instanceId: String, _ tags: [String: String?], completion: @escaping (Error?) -> Void) {
        guard let device = deviceId(instanceId) else {
            completion(PushNotificationsError.error("[PushNotifications] - the device is not registered yet: call `start` and register for remote notifications first"))
            return
        }
        var payload: [String: Any] = [:]
        for (k, v) in tags { payload[k] = v ?? NSNull() }
        guard let url = URL(string: "\(Endpoint.current)/device_api/v1/instances/\(enc(instanceId))/devices/apns/\(enc(device))/tags") else { return }
        send("PUT", url, ["tags": payload]) { status, text in
            DispatchQueue.main.async {
                if (200..<300).contains(status) {
                    completion(nil)
                } else {
                    completion(PushNotificationsError.error("[PushNotifications] - setTags failed (\(status)): \(text)"))
                }
            }
        }
    }

    static func send(_ method: String, _ url: URL, _ body: [String: Any]?, completion: @escaping (Int, String) -> Void) {
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("hibira-push-ios \(SDK.version)", forHTTPHeaderField: "x-hibira-library")
        if let body = body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        URLSession.shared.dataTask(with: req) { data, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            completion(status, data.flatMap { String(data: $0, encoding: .utf8) } ?? "")
        }.resume()
    }
}
