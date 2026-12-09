#if os(iOS)
import UIKit

/// How in-app messages look.
public struct InAppStyle {
    /// Primary button color.
    public var accentColor: UIColor
    /// Text color on the primary button.
    public var accentTextColor: UIColor

    public init(accentColor: UIColor = UIColor(red: 0.145, green: 0.388, blue: 0.922, alpha: 1), accentTextColor: UIColor = .white) {
        self.accentColor = accentColor
        self.accentTextColor = accentTextColor
    }
}

/// In-app messages made in the Hibira portal or API, shown inside the app.
///
/// ```swift
/// HibiraInApp.start(instanceId: "YOUR_INSTANCE_ID")
/// HibiraInApp.trigger("checkout")
/// ```
///
/// Messages load at each app session (after 30 minutes away) and those set to
/// "When the app opens" show then; event messages show on `trigger(_:)`. One
/// message per trigger, the highest priority that may show; frequency is kept
/// on the device. Before the device is registered for push, only messages for
/// every device are shown.
public enum HibiraInApp {
    /// Return true to handle a button yourself and skip the default action.
    public static var actionHandler: ((InAppMessage, InAppMessage.Button) -> Bool)?
    /// Called when a message appears.
    public static var onShow: ((InAppMessage) -> Void)?
    public static var style = InAppStyle()
    /// Language for translated messages before the device is registered; defaults to the system's.
    public static var locale: String?

    private static var instanceId: String?
    private static var messages: [InAppMessage] = []
    private static var loaded = false
    private static var pendingTriggers: [String] = []
    private static var session = Set<String>()
    private static var current: InAppPresenter?
    private static var queue: [InAppMessage] = []

    /// Starts in-app messages for an instance. Call once, for example in
    /// `application(_:didFinishLaunchingWithOptions:)`.
    public static func start(instanceId: String) {
        self.instanceId = instanceId
        Engage.install(instanceId) { inst, isNew in
            guard inst == instanceId, isNew else { return }
            session.removeAll()
            load(inst) { fire { $0.trigger.type == "session_start" } }
        }
    }

    /// Shows the messages set to `trigger(event)`.
    public static func trigger(_ event: String) {
        DispatchQueue.main.async {
            if !loaded {
                pendingTriggers.append(event)
                return
            }
            fire { $0.trigger.type == "event" && $0.trigger.event == event }
        }
    }

    /// Removes the message on screen and forgets queued ones.
    public static func stop() {
        DispatchQueue.main.async {
            queue.removeAll()
            current?.dismiss()
            current = nil
        }
    }

    /// Forgets which messages this device has seen.
    public static func resetFrequency() {
        guard let inst = instanceId else { return }
        UserDefaults.standard.removeObject(forKey: shownKey(inst))
        session.removeAll()
    }

    /// The messages loaded for this session.
    public static var loadedMessages: [InAppMessage] { return messages }

    private static func load(_ inst: String, then: @escaping () -> Void) {
        let base = "\(Endpoint.current)/device_api/v1/instances/\(Engage.enc(inst))"
        let path: String
        if let device = Engage.deviceId(inst) {
            path = "\(base)/devices/apns/\(Engage.enc(device))/in-app"
        } else {
            path = "\(base)/in-app?locale=\(Engage.enc(locale ?? Engage.locale))"
        }
        guard let url = URL(string: path) else { return }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("hibira-push-ios \(SDK.version)", forHTTPHeaderField: "x-hibira-library")
        URLSession.shared.dataTask(with: req) { data, response, _ in
            let ok = ((response as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2
            let list = ok ? data.map(InAppMessage.decodeList) ?? [] : []
            DispatchQueue.main.async {
                messages = list
                loaded = true
                then()
                let pending = pendingTriggers
                pendingTriggers.removeAll()
                for e in pending { fire { $0.trigger.type == "event" && $0.trigger.event == e } }
            }
        }.resume()
    }

    private static func fire(_ matching: (InAppMessage) -> Bool) {
        guard let inst = instanceId else { return }
        let shown = readShown(inst)
        guard let m = InAppRules.pick(messages, matching: matching, shown: { shown[$0] }, session: session, now: Date()) else { return }
        let delay = Double(min(60, max(0, m.trigger.delaySeconds ?? 0)))
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { enqueue(m) }
    }

    private static func enqueue(_ m: InAppMessage) {
        if current != nil {
            if !queue.contains(where: { $0.id == m.id }) { queue.append(m) }
            return
        }
        show(m)
    }

    private static func show(_ m: InAppMessage) {
        guard let inst = instanceId else { return }
        guard InAppRules.eligible(m, shown: readShown(inst)[m.id], shownThisSession: session.contains(m.id), now: Date()),
              let scene = activeScene() else { return next() }
        let p = InAppPresenter(message: m, style: style, scene: scene, closeLabel: InAppRules.closeLabel(Engage.locale))
        p.onButton = { b in closed(m, b) }
        p.onDismiss = { closed(m, nil) }
        current = p
        p.present()
        recordShown(inst, m.id)
        session.insert(m.id)
        report(inst, "iam_impression", m.id, nil)
        onShow?(m)
    }

    private static func closed(_ m: InAppMessage, _ b: InAppMessage.Button?) {
        guard let inst = instanceId else { return }
        current = nil
        if let b = b, b.action != "dismiss" {
            report(inst, "iam_click", m.id, b.id)
            act(inst, m, b)
        } else {
            report(inst, "iam_dismiss", m.id, b?.id)
        }
        next()
    }

    private static func next() {
        if !queue.isEmpty { show(queue.removeFirst()) }
    }

    private static func act(_ inst: String, _ m: InAppMessage, _ b: InAppMessage.Button) {
        if actionHandler?(m, b) == true { return }
        switch b.action {
        case "url":
            if let s = b.url, s.lowercased().hasPrefix("https://"), let u = URL(string: s) { UIApplication.shared.open(u) }
        case "deeplink":
            if let u = InAppRules.safeLink(b.url) { UIApplication.shared.open(u) }
        case "tag":
            if let k = b.tagKey { Engage.setTags(inst, [k: b.tagValue ?? ""]) { _ in } }
        default:
            break
        }
    }

    private static func report(_ inst: String, _ event: String, _ id: String, _ button: String?) {
        var body: [String: Any] = ["event": event, "messageId": id]
        if let b = button { body["buttonId"] = b }
        if let d = Engage.deviceId(inst) { body["deviceId"] = d }
        Engage.report(inst, body)
    }

    private static func activeScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    private static func shownKey(_ inst: String) -> String { return "io.hibira.push.inapp.\(inst)" }

    private static func readShown(_ inst: String) -> [String: InAppShown] {
        guard let data = UserDefaults.standard.data(forKey: shownKey(inst)),
              let v = try? JSONDecoder().decode([String: InAppShown].self, from: data) else { return [:] }
        return v
    }

    private static func recordShown(_ inst: String, _ id: String) {
        var all = readShown(inst)
        let c = all[id] ?? InAppShown(count: 0, last: .distantPast)
        all[id] = InAppShown(count: c.count + 1, last: Date())
        if let data = try? JSONEncoder().encode(all) { UserDefaults.standard.set(data, forKey: shownKey(inst)) }
    }
}

/// Shows one message in its own window above the app: a dimmed modal, full
/// screen, or a banner that leaves the rest of the app usable.
final class InAppPresenter: NSObject {
    var onButton: ((InAppMessage.Button) -> Void)?
    var onDismiss: (() -> Void)?
    private let message: InAppMessage
    private let style: InAppStyle
    private let window: UIWindow
    private let closeLabel: String
    private var done = false

    init(message: InAppMessage, style: InAppStyle, scene: UIWindowScene, closeLabel: String) {
        self.message = message
        self.style = style
        self.closeLabel = closeLabel
        let layout = message.content.layout
        let banner = layout == "banner_top" || layout == "banner_bottom"
        window = banner ? PassthroughWindow(windowScene: scene) : UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.backgroundColor = .clear
        super.init()
    }

    func present() {
        let vc = UIViewController()
        vc.view.backgroundColor = .clear
        let layout = message.content.layout
        let banner = layout == "banner_top" || layout == "banner_bottom"
        let fullscreen = layout == "fullscreen"

        if !banner && !fullscreen {
            let dim = UIControl()
            dim.backgroundColor = UIColor.black.withAlphaComponent(0.45)
            dim.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
            dim.isAccessibilityElement = false
            dim.translatesAutoresizingMaskIntoConstraints = false
            vc.view.addSubview(dim)
            NSLayoutConstraint.activate([
                dim.topAnchor.constraint(equalTo: vc.view.topAnchor), dim.bottomAnchor.constraint(equalTo: vc.view.bottomAnchor),
                dim.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor), dim.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor),
            ])
        }

        let card = AccessibleCard()
        card.onEscape = { [weak self] in self?.closeTapped() }
        card.backgroundColor = .systemBackground
        card.layer.cornerRadius = fullscreen ? 0 : (banner ? 12 : 16)
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = fullscreen ? 0 : 0.18
        card.layer.shadowRadius = 16
        card.layer.shadowOffset = CGSize(width: 0, height: 8)
        card.accessibilityViewIsModal = !banner
        card.translatesAutoresizingMaskIntoConstraints = false
        vc.view.addSubview(card)
        (window as? PassthroughWindow)?.hitArea = card

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = fullscreen ? .center : .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        let c = message.content
        if let s = c.imageURL, !banner, let url = URL(string: s) {
            let img = UIImageView()
            img.contentMode = .scaleAspectFill
            img.clipsToBounds = true
            img.layer.cornerRadius = 10
            img.isHidden = true
            img.isAccessibilityElement = false
            img.heightAnchor.constraint(equalToConstant: fullscreen ? 260 : 160).isActive = true
            stack.addArrangedSubview(img)
            if fullscreen { img.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
            URLSession.shared.dataTask(with: url) { data, _, _ in
                guard let data = data, let image = UIImage(data: data) else { return }
                DispatchQueue.main.async { img.image = image; img.isHidden = false }
            }.resume()
        }
        if let t = c.title {
            let l = label(t, style: banner ? .headline : .title3, bold: true, color: .label, center: fullscreen)
            l.accessibilityTraits.insert(.header)
            stack.addArrangedSubview(l)
        }
        if let b = c.body {
            stack.addArrangedSubview(label(b, style: .body, bold: false, color: .secondaryLabel, center: fullscreen))
        }
        let buttons = c.buttons ?? []
        if !buttons.isEmpty {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 8
            row.distribution = banner ? .fill : .fillEqually
            row.alignment = .center
            for (i, b) in buttons.enumerated() {
                row.addArrangedSubview(button(b, primary: i == 0))
            }
            if banner {
                let spacer = UIView()
                spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
                row.addArrangedSubview(spacer)
            }
            stack.setCustomSpacing(14, after: stack.arrangedSubviews.last ?? stack)
            stack.addArrangedSubview(row)
        }

        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.tintColor = .secondaryLabel
        close.accessibilityLabel = closeLabel
        close.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        close.toolTip = closeLabel
        close.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(close)

        let safe = vc.view.safeAreaLayoutGuide
        var cs: [NSLayoutConstraint] = [
            close.topAnchor.constraint(equalTo: fullscreen ? safe.topAnchor : card.topAnchor, constant: 4),
            close.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -4),
            close.widthAnchor.constraint(equalToConstant: 44), close.heightAnchor.constraint(equalToConstant: 44),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: banner ? -52 : -20),
        ]
        if fullscreen {
            cs += [
                card.topAnchor.constraint(equalTo: vc.view.topAnchor), card.bottomAnchor.constraint(equalTo: vc.view.bottomAnchor),
                card.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor), card.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor),
                stack.centerYAnchor.constraint(equalTo: safe.centerYAnchor),
                stack.topAnchor.constraint(greaterThanOrEqualTo: safe.topAnchor, constant: 56),
            ]
        } else {
            cs += [
                stack.topAnchor.constraint(equalTo: card.topAnchor, constant: banner ? 14 : 20),
                stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: banner ? -14 : -20),
                card.centerXAnchor.constraint(equalTo: vc.view.centerXAnchor),
                card.widthAnchor.constraint(lessThanOrEqualToConstant: banner ? 640 : 420),
                card.leadingAnchor.constraint(greaterThanOrEqualTo: safe.leadingAnchor, constant: banner ? 8 : 16),
            ]
            let wide = card.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: banner ? 8 : 16)
            wide.priority = .defaultHigh
            cs.append(wide)
            switch layout {
            case "banner_top": cs.append(card.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8))
            case "banner_bottom": cs.append(card.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8))
            default: cs.append(card.centerYAnchor.constraint(equalTo: vc.view.centerYAnchor))
            }
        }
        NSLayoutConstraint.activate(cs)

        window.rootViewController = vc
        window.isHidden = false
        if !banner { window.makeKey() }
        if !UIAccessibility.isReduceMotionEnabled {
            card.alpha = 0
            card.transform = CGAffineTransform(translationX: 0, y: layout == "banner_bottom" ? 12 : (layout == "banner_top" ? -12 : 0)).scaledBy(x: banner ? 1 : 0.96, y: banner ? 1 : 0.96)
            UIView.animate(withDuration: 0.22) { card.alpha = 1; card.transform = .identity }
        }
        UIAccessibility.post(notification: banner ? .layoutChanged : .screenChanged, argument: card)
    }

    func dismiss() {
        guard !done else { return }
        done = true
        window.isHidden = true
        window.rootViewController = nil
    }

    @objc private func closeTapped() {
        guard !done else { return }
        dismiss()
        onDismiss?()
    }

    @objc private func buttonTapped(_ sender: UIButton) {
        guard !done, let buttons = message.content.buttons, sender.tag < buttons.count else { return }
        dismiss()
        onButton?(buttons[sender.tag])
    }

    private func label(_ text: String, style: UIFont.TextStyle, bold: Bool, color: UIColor, center: Bool) -> UILabel {
        let l = UILabel()
        l.text = text
        l.numberOfLines = 0
        l.textColor = color
        l.textAlignment = center ? .center : .natural
        let base = UIFont.preferredFont(forTextStyle: style)
        l.font = bold ? UIFont(descriptor: base.fontDescriptor.withSymbolicTraits(.traitBold) ?? base.fontDescriptor, size: 0) : base
        l.adjustsFontForContentSizeCategory = true
        return l
    }

    private func button(_ b: InAppMessage.Button, primary: Bool) -> UIButton {
        var config: UIButton.Configuration = primary ? .filled() : .bordered()
        config.title = b.label
        config.cornerStyle = .medium
        config.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16)
        if primary {
            config.baseBackgroundColor = style.accentColor
            config.baseForegroundColor = style.accentTextColor
        } else {
            config.baseForegroundColor = .label
        }
        let btn = UIButton(configuration: config)
        btn.tag = (message.content.buttons ?? []).firstIndex(of: b) ?? 0
        btn.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        btn.addTarget(self, action: #selector(buttonTapped(_:)), for: .touchUpInside)
        return btn
    }
}

/// A window that only takes touches on its message, so the app under a
/// banner keeps working.
final class PassthroughWindow: UIWindow {
    weak var hitArea: UIView?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let area = hitArea, let hit = super.hitTest(point, with: event) else { return nil }
        return hit.isDescendant(of: area) ? hit : nil
    }
}

/// The message card: VoiceOver's escape gesture closes it.
final class AccessibleCard: UIView {
    var onEscape: (() -> Void)?

    override func accessibilityPerformEscape() -> Bool {
        onEscape?()
        return true
    }
}
#endif
