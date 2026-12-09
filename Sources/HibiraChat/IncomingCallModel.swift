import Combine
import Foundation

/// The call ringing for the user right now: started by someone else and not
/// yet joined, declined or ended. Show an answer / decline screen while
/// ``ringing`` is set.
@MainActor
public final class IncomingCallModel: ObservableObject {
    @Published public private(set) var ringing: ChatCall?

    private let client: ChatClient
    private var listener: Task<Void, Never>?

    public init(client: ChatClient) {
        self.client = client
    }

    /// Starts listening to `chat.call` events; safe to call again.
    public func start() {
        guard listener == nil else { return }
        let events = client.callEventStream()
        listener = Task { [weak self] in
            for await e in events {
                guard let self = self else { return }
                self.apply(e)
            }
        }
    }

    public func stop() {
        listener?.cancel()
        listener = nil
    }

    /// Declines the ringing call.
    public func decline() async throws {
        guard let c = ringing else { return }
        ringing = nil
        try await client.declineCall(c.conversationId, callId: c.id)
    }

    /// Forgets the ringing call (for example after joining it).
    public func dismiss() {
        ringing = nil
    }

    func apply(_ e: ChatCallEvent) {
        let me = client.userId
        let c = e.call
        if e.action == "started" && c.startedBy != me && !c.has(me) {
            ringing = c
            return
        }
        guard ringing?.id == c.id else { return }
        if e.action == "ended" || c.isEnded || c.has(me) || c.declined.contains(me) {
            ringing = nil
        } else {
            ringing = c
        }
    }
}
