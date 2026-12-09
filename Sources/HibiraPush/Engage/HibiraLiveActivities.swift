#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import Foundation

/// iOS Live Activities updated, started and ended through Hibira Push.
///
/// Call `track` once at launch, after `PushNotifications.shared.start`, for
/// each `ActivityAttributes` type your app uses:
///
/// ```swift
/// HibiraLiveActivities.track(MatchAttributes.self)
/// ```
///
/// The SDK then sends Hibira the type's push-to-start token (iOS 17.2+) and
/// the update token of every activity of that type, whether your server
/// started it with a push or the app started it with
/// `Activity.request(attributes:content:pushType: .token)`. Your server
/// starts activities on users' or interests' devices and updates or ends
/// one by its `activity.id` with `POST /publish_api/v1/instances/{instance}/live_activities`.
/// The server's `attributes_type` is the Swift type name (`MatchAttributes`).
@available(iOS 16.1, *)
public enum HibiraLiveActivities {
    private static let lock = NSLock()
    private static var trackedTypes = Set<String>()
    private static var observed = Set<String>()

    /// Starts sending the tokens of one ActivityAttributes type (idempotent).
    public static func track<A: ActivityAttributes>(_ type: A.Type) {
        let name = String(describing: A.self)
        lock.lock()
        let isNew = trackedTypes.insert(name).inserted
        lock.unlock()
        guard isNew else { return }
        #if compiler(>=5.9.2)
        if #available(iOS 17.2, *) {
            Task {
                for await data in Activity<A>.pushToStartTokenUpdates {
                    send(type: name, activityId: nil, token: hex(data))
                }
            }
        }
        #endif
        Task {
            for await activity in Activity<A>.activityUpdates {
                observe(activity)
            }
        }
        for activity in Activity<A>.activities {
            observe(activity)
        }
    }

    /// Sends the update token of an activity the app started with
    /// `pushType: .token`. `track` already does this for every activity of
    /// a tracked type; calling it again is harmless.
    public static func observe<A: ActivityAttributes>(_ activity: Activity<A>) {
        let name = String(describing: A.self)
        let id = activity.id
        lock.lock()
        let isNew = observed.insert(id).inserted
        lock.unlock()
        guard isNew else { return }
        Task {
            for await data in activity.pushTokenUpdates {
                send(type: name, activityId: id, token: hex(data))
            }
        }
        Task {
            for await state in activity.activityStateUpdates where state == .ended || state == .dismissed {
                remove(type: name, activityId: id)
                lock.lock()
                observed.remove(id)
                lock.unlock()
                break
            }
        }
    }

    static func hex(_ data: Data) -> String {
        return data.map { String(format: "%02x", $0) }.joined()
    }

    static func path(_ instanceId: String, _ device: String, type: String, activityId: String?) -> String {
        var p = "\(Endpoint.current)/device_api/v1/instances/\(Engage.enc(instanceId))/devices/apns/\(Engage.enc(device))/live-activities/\(Engage.enc(type))"
        if let id = activityId {
            p += "/\(Engage.enc(id))"
        }
        return p
    }

    /// Sends a token once the device is registered (it retries for a few
    /// minutes while registration finishes).
    private static func send(type: String, activityId: String?, token: String, attempt: Int = 0) {
        guard let instanceId = PushNotificationsStatic.currentInstanceId,
              let device = Engage.deviceId(instanceId) else {
            if attempt < 30 {
                DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
                    send(type: type, activityId: activityId, token: token, attempt: attempt + 1)
                }
            }
            return
        }
        guard let url = URL(string: path(instanceId, device, type: type, activityId: activityId)) else { return }
        Engage.send("PUT", url, ["token": token]) { status, _ in
            if status == 0 || status >= 500, attempt < 30 {
                DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
                    send(type: type, activityId: activityId, token: token, attempt: attempt + 1)
                }
            }
        }
    }

    private static func remove(type: String, activityId: String) {
        guard let instanceId = PushNotificationsStatic.currentInstanceId,
              let device = Engage.deviceId(instanceId),
              let url = URL(string: path(instanceId, device, type: type, activityId: activityId)) else { return }
        Engage.send("DELETE", url, nil) { _, _ in }
    }
}
#endif
