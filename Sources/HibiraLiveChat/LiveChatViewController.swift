#if canImport(UIKit) && canImport(WebKit)
import UIKit
import WebKit

/// The chat, full screen, in a web view. Present it modally, push it, or
/// use ``LiveChatView`` in SwiftUI. It dismisses itself when the visitor
/// closes the chat, unless `onEvent` is set and handles `.close` itself.
public final class LiveChatViewController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    public let options: LiveChatOptions
    /// Called on the main thread for each ``LiveChatEvent``.
    public var onEvent: ((LiveChatEvent) -> Void)?
    /// Whether `.close` dismisses the controller (default true).
    public var dismissOnClose = true

    private var webView: WKWebView!

    public init(_ options: LiveChatOptions) {
        self.options = options
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public override func loadView() {
        let config = WKWebViewConfiguration()
        // The visitor's chat continues on the next open: keep the page's storage.
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.userContentController.add(WeakHandler(self), name: "hibira")
        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground
        view = webView
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        webView.load(URLRequest(url: HibiraLiveChat.url(options)))
    }

    deinit {
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "hibira")
    }

    public func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let e = HibiraLiveChat.event(message.body) else { return }
        onEvent?(e)
        if e == .close && dismissOnClose {
            if let nav = navigationController, nav.viewControllers.first !== self {
                nav.popViewController(animated: true)
            } else {
                dismiss(animated: true)
            }
        }
    }

    public func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { return decisionHandler(.cancel) }
        if action.targetFrame?.isMainFrame == false || HibiraLiveChat.staysInChat(url, options: options) {
            return decisionHandler(.allow)
        }
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
    }

    // Links that open a new window (target=_blank) go to the system.
    public func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { UIApplication.shared.open(url) }
        return nil
    }
}

/// Breaks the retain cycle between WKUserContentController and the controller.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        target?.userContentController(c, didReceive: m)
    }
}

public extension HibiraLiveChat {
    /// Presents the chat full screen from `presenter`.
    @discardableResult
    static func present(_ options: LiveChatOptions, from presenter: UIViewController, onEvent: ((LiveChatEvent) -> Void)? = nil) -> LiveChatViewController {
        let vc = LiveChatViewController(options)
        vc.onEvent = onEvent
        vc.modalPresentationStyle = .fullScreen
        presenter.present(vc, animated: true)
        return vc
    }
}

#if canImport(SwiftUI)
import SwiftUI

/// The chat as a SwiftUI view, for a sheet or a navigation destination:
///
/// ```swift
/// .fullScreenCover(isPresented: $chat) {
///     LiveChatView(LiveChatOptions(workspace: "ws_...")) { if $0 == .close { chat = false } }
/// }
/// ```
public struct LiveChatView: UIViewControllerRepresentable {
    let options: LiveChatOptions
    let onEvent: ((LiveChatEvent) -> Void)?

    public init(_ options: LiveChatOptions, onEvent: ((LiveChatEvent) -> Void)? = nil) {
        self.options = options
        self.onEvent = onEvent
    }

    public func makeUIViewController(context: Context) -> LiveChatViewController {
        let vc = LiveChatViewController(options)
        vc.onEvent = onEvent
        // SwiftUI owns the presentation: report .close, let the binding dismiss.
        vc.dismissOnClose = onEvent == nil
        return vc
    }

    public func updateUIViewController(_ vc: LiveChatViewController, context: Context) {
        vc.onEvent = onEvent
    }
}
#endif
#endif
