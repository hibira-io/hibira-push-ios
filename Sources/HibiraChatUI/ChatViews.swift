import HibiraChat
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// The reactions offered on a long press, in order.
public let defaultChatReactions = ["👍", "❤️", "😂", "😮", "😢", "🙏"]

private let avatarColors: [UInt32] = [0xE5484D, 0xF76B15, 0xFFB224, 0x30A46C, 0x12A594, 0x0090FF, 0x6E56CF, 0xD6409F]

/// A user's picture, or their initials on a colour picked from their ID.
public struct ChatAvatar: View {
    @Environment(\.chatUI) private var ui
    let userId: String?
    let name: String?
    let size: CGFloat

    public init(userId: String?, name: String? = nil, size: CGFloat = 36) {
        self.userId = userId
        self.name = name
        self.size = size
    }

    public var body: some View {
        let label = name ?? userId.map(ui.displayName) ?? ""
        let fallback = Circle()
            .fill(Color(chatHex: avatarColors[ChatFormat.colorIndex(userId ?? label, count: avatarColors.count)]))
            .overlay(Text(ChatFormat.initials(label)).font(.system(size: size * 0.4, weight: .semibold)).foregroundColor(.white))
        Group {
            if let id = userId, let url = ui.avatarURL(id) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    fallback
                }
                .clipShape(Circle())
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The user's conversations, latest first, with avatar, title, last-message
/// preview, time and unread badge. Live, with pull to refresh and paging.
public struct ConversationListView: View {
    @Environment(\.chatUI) private var ui
    @Environment(\.colorScheme) private var scheme
    @StateObject private var model: ConversationListModel
    private let client: ChatClient
    private let onSelect: (ChatConversation) -> Void
    private let title: ((ChatConversation) -> String)?

    /// - Parameters:
    ///   - previews: ask the server for each conversation's last message.
    ///   - title: the row title (default: the name, or the other members' names).
    public init(client: ChatClient, previews: Bool = true, pageSize: Int = 30,
                title: ((ChatConversation) -> String)? = nil, onSelect: @escaping (ChatConversation) -> Void) {
        self.client = client
        self.onSelect = onSelect
        self.title = title
        _model = StateObject(wrappedValue: ConversationListModel(client: client, pageSize: pageSize, previews: previews))
    }

    public var body: some View {
        let c = ui.resolved(scheme)
        ZStack {
            c.background.ignoresSafeArea()
            if model.loading && model.conversations.isEmpty {
                ProgressView()
            } else if model.conversations.isEmpty {
                Text(ui.strings.noConversations).foregroundColor(c.mutedText).padding(24)
            } else {
                List {
                    ForEach(model.conversations) { conv in
                        Button { onSelect(conv) } label: { row(conv, c) }
                            .buttonStyle(.plain)
                            .listRowBackground(c.background)
                            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                            .onAppear {
                                if conv.id == model.conversations.last?.id { Task { await model.loadMore() } }
                            }
                    }
                    if model.loadingMore {
                        HStack { Spacer(); ProgressView(); Spacer() }.listRowBackground(c.background)
                    }
                }
                .listStyle(.plain)
                .refreshable { await model.refresh() }
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private func row(_ conv: ChatConversation, _ c: ChatColors) -> some View {
        let me = client.userId
        let name = title?(conv) ?? ChatFormat.title(conv, me: me, displayName: ui.displayName)
        let unread = conv.unread ?? 0
        let others = conv.members.filter { $0.userId != me }
        return HStack(spacing: 12) {
            if others.count == 1 {
                ChatAvatar(userId: others[0].userId, size: 48)
            } else {
                ChatAvatar(userId: conv.id, name: name, size: 48)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(name).font(.system(size: 16, weight: unread > 0 ? .bold : .semibold)).foregroundColor(c.text).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(ChatFormat.listTime(conv.lastMessage?.createdAt ?? conv.updatedAt, strings: ui.strings))
                        .font(.system(size: 12)).foregroundColor(unread > 0 ? c.accent : c.mutedText)
                }
                HStack {
                    Text(ChatFormat.preview(conv.lastMessage, strings: ui.strings, me: me, displayName: ui.displayName, language: ui.locale))
                        .font(.system(size: 14)).foregroundColor(unread > 0 ? c.text : c.mutedText).lineLimit(1)
                    Spacer(minLength: 8)
                    if unread > 0 {
                        Text(unread > 99 ? "99+" : "\(unread)")
                            .font(.system(size: 12, weight: .bold)).foregroundColor(c.onAccent)
                            .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
                            .background(Capsule().fill(c.accent))
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(unread > 0 ? "\(name), \(unread)" : name)
        .accessibilityAddTraits(.isButton)
    }
}

/// "Ann is typing…" for the members typing now.
public struct ChatTypingIndicator: View {
    @Environment(\.chatUI) private var ui
    @Environment(\.colorScheme) private var scheme
    let users: [String]

    public init(users: [String]) { self.users = users }

    public var body: some View {
        let s = ui.strings
        if !users.isEmpty {
            Text(users.count == 1 ? s.format(s.typingOne, ["name": ui.displayName(users[0])]) : s.format(s.typingMany, ["count": "\(users.count)"]))
                .font(.system(size: 12)).foregroundColor(ui.resolved(scheme).mutedText)
                .padding(.horizontal, 16).padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The message box: grows with the text, calls `onTyping` as the user types,
/// and shows a file button when `onAttach` is given.
public struct ChatComposer: View {
    @Environment(\.chatUI) private var ui
    @Environment(\.colorScheme) private var scheme
    @State private var text = ""
    @State private var busy = false
    let onSend: (String) async throws -> Void
    let onTyping: () -> Void
    let onAttach: (() -> Void)?
    let editing: ChatMessage?
    let onCancelEdit: () -> Void
    let replyTo: ChatMessage?
    let onCancelReply: () -> Void

    public init(editing: ChatMessage? = nil, onTyping: @escaping () -> Void = {}, onAttach: (() -> Void)? = nil,
                onCancelEdit: @escaping () -> Void = {}, replyTo: ChatMessage? = nil,
                onCancelReply: @escaping () -> Void = {}, onSend: @escaping (String) async throws -> Void) {
        self.replyTo = replyTo
        self.onCancelReply = onCancelReply
        self.onSend = onSend
        self.onTyping = onTyping
        self.onAttach = onAttach
        self.editing = editing
        self.onCancelEdit = onCancelEdit
    }

    public var body: some View {
        let c = ui.resolved(scheme)
        let s = ui.strings
        let canSend = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !busy
        VStack(spacing: 0) {
            Divider()
            if editing != nil {
                HStack {
                    Text(s.editing).font(.system(size: 12)).foregroundColor(c.mutedText)
                    Spacer()
                    Button(s.cancel) { text = ""; onCancelEdit() }.font(.system(size: 12)).foregroundColor(c.accent)
                }
                .padding(.horizontal, 16).padding(.vertical, 6).background(c.surface)
            } else if let r = replyTo {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.format(s.replyingTo, ["name": r.name ?? ui.displayName(r.sender ?? "")]))
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(c.accent)
                        Text(r.text.isEmpty ? (r.attachments.first?.name ?? "") : r.text)
                            .font(.system(size: 12)).foregroundColor(c.mutedText).lineLimit(1)
                    }
                    Spacer()
                    Button(action: onCancelReply) { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)) }
                        .buttonStyle(.plain).foregroundColor(c.mutedText).accessibilityLabel(s.cancel)
                }
                .padding(.horizontal, 16).padding(.vertical, 6).background(c.surface)
                .accessibilityIdentifier("chat-replying")
            }
            HStack(alignment: .bottom, spacing: 6) {
                if let onAttach = onAttach, editing == nil {
                    Button(action: onAttach) {
                        Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundColor(c.mutedText)
                            .frame(width: 40, height: 40).background(Circle().fill(c.surface))
                    }
                    .buttonStyle(.plain).disabled(busy).accessibilityLabel(s.attach)
                }
                field(c, s)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 20).fill(c.surface))
                Button {
                    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    busy = true
                    Task {
                        do {
                            try await onSend(value)
                            text = ""
                        } catch {}
                        busy = false
                    }
                } label: {
                    Group {
                        if busy {
                            ProgressView()
                        } else {
                            Image(systemName: editing != nil ? "checkmark" : "arrow.up").font(.system(size: 17, weight: .bold))
                                .foregroundColor(canSend ? c.onAccent : c.mutedText)
                        }
                    }
                    .frame(width: 40, height: 40).background(Circle().fill(canSend ? c.accent : c.surface))
                }
                .buttonStyle(.plain).disabled(!canSend).accessibilityLabel(editing != nil ? s.save : s.send)
            }
            .padding(8)
        }
        .background(c.background)
        .onAppear { if let e = editing { text = e.text } }
        .onChange(of: editing?.seq) { _ in if let e = editing { text = e.text } }
        .onChange(of: text) { v in if !v.isEmpty && editing == nil { onTyping() } }
    }

    @ViewBuilder private func field(_ c: ChatColors, _ s: ChatStrings) -> some View {
        if #available(iOS 16, macOS 13, *) {
            TextField(s.placeholder, text: $text, axis: .vertical)
                .lineLimit(1...6).textFieldStyle(.plain).font(.system(size: c.fontSize)).foregroundColor(c.text)
        } else {
            TextField(s.placeholder, text: $text)
                .textFieldStyle(.plain).font(.system(size: c.fontSize)).foregroundColor(c.text)
        }
    }
}

/// One conversation, ready to use: bubbles grouped by sender with day
/// separators (older pages load as the user scrolls up), "Seen", typing,
/// reactions, images and files, quoted replies, link previews, a pinned bar,
/// and a long-press menu to react, reply, copy, forward, pin, edit, delete,
/// translate or report.
public struct ConversationView: View {
    @Environment(\.chatUI) private var ui
    @Environment(\.colorScheme) private var scheme
    @StateObject private var model: ConversationModel
    @State private var editing: ChatMessage?
    @State private var replyTo: ChatMessage?
    @State private var pinned: [ChatMessage] = []
    @State private var notice = ""
    @State private var importing = false
    private let client: ChatClient
    private let language: String?
    private let reactions: [String]
    private let allowAttachments: Bool
    private let onOpenAttachment: ((ChatAttachment) -> Void)?
    private let showNames: Bool?
    private let onForward: ((ChatMessage) -> Void)?
    private let pins: Bool

    /// - Parameters:
    ///   - language: show messages translated into this language, and offer Translate.
    ///   - allowAttachments: show the file button (the system file importer).
    ///   - onOpenAttachment: opens a tapped file (default: its link).
    ///   - showNames: senders' names above their messages (default: in groups of 3+).
    ///   - pins: offer Pin / Unpin and show the pinned bar at the top.
    ///   - onForward: offers Forward and gets the message; pick the target and
    ///     call ``ChatClient/forward(_:from:seq:)`` (default: no Forward).
    public init(client: ChatClient, conversationId: String, pageSize: Int = 50, language: String? = nil,
                reactions: [String] = defaultChatReactions, allowAttachments: Bool = true,
                showNames: Bool? = nil, pins: Bool = true, onOpenAttachment: ((ChatAttachment) -> Void)? = nil,
                onForward: ((ChatMessage) -> Void)? = nil) {
        self.pins = pins
        self.onForward = onForward
        self.client = client
        self.language = language
        self.reactions = reactions
        self.allowAttachments = allowAttachments
        self.onOpenAttachment = onOpenAttachment
        self.showNames = showNames
        _model = StateObject(wrappedValue: ConversationModel(client: client, conversationId: conversationId, pageSize: pageSize))
    }

    public var body: some View {
        let c = ui.resolved(scheme)
        let s = ui.strings
        VStack(spacing: 0) {
            if let p = pinned.first {
                HStack(spacing: 8) {
                    Image(systemName: "pin.fill").font(.system(size: 13)).foregroundColor(c.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pinned.count > 1 ? "\(s.pinned) · \(pinned.count)" : s.pinned)
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(c.accent)
                        Text(p.text(for: language).isEmpty ? (p.attachments.first?.name ?? "") : p.text(for: language))
                            .font(.system(size: 13)).foregroundColor(c.text).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16).padding(.vertical, 8).background(c.surface)
                .accessibilityIdentifier("chat-pinned")
                Divider()
            }
            ZStack {
                c.background
                if model.loading && model.messages.isEmpty {
                    ProgressView()
                } else if model.error != nil && model.messages.isEmpty && !model.closed {
                    VStack(spacing: 12) {
                        Text(s.loadError).foregroundColor(c.mutedText)
                        Button(s.retry) { Task { await model.refresh() } }.foregroundColor(c.accent)
                    }
                } else if model.messages.isEmpty {
                    Text(s.noMessages).foregroundColor(c.mutedText)
                } else {
                    messageList(c, s)
                }
            }
            ChatTypingIndicator(users: model.typing.sorted())
            if !notice.isEmpty {
                Text(notice).font(.system(size: 12)).foregroundColor(c.mutedText).padding(6)
            }
            if model.closed {
                Divider()
                Text(s.closed).foregroundColor(c.mutedText).frame(maxWidth: .infinity).padding(16)
            } else {
                ChatComposer(editing: editing, onTyping: { model.userIsTyping() },
                             onAttach: allowAttachments ? { importing = true } : nil,
                             onCancelEdit: { editing = nil }, replyTo: replyTo,
                             onCancelReply: { replyTo = nil }) { text in
                    if let e = editing {
                        try await model.edit(e.seq, text: text)
                        editing = nil
                    } else {
                        try await model.send(text, replyTo: replyTo?.seq)
                        replyTo = nil
                    }
                }
            }
        }
        .background(c.background)
        .onAppear {
            model.start()
            if pins { Task { if let list = try? await client.pins(model.conversationId) { pinned = list } } }
        }
        .onDisappear { model.stop() }
        .onChange(of: model.messages) { list in if pins { pinned = ChatFormat.mergePins(pinned, list) } }
        .onChange(of: model.lastSeq) { _ in Task { try? await model.markRead() } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { result in
            guard case .success(let url) = result else { return }
            Task { await upload(url) }
        }
    }

    private func messageList(_ c: ChatColors, _ s: ChatStrings) -> some View {
        let me = client.userId
        let rows = ChatFormat.rows(model.messages, strings: s)
        let group = showNames ?? ((model.conversation?.members.count ?? 0) > 2)
        let seen: Int = {
            guard let m = model.messages.last(where: { $0.sender == me && !$0.isDeleted }) else { return 0 }
            return model.readBy(m.seq).isEmpty ? 0 : m.seq
        }()
        // Drawn upside down so the newest message sits at the bottom and
        // the list starts there.
        return ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(rows.reversed()) { row in
                    rowView(row, c, s, me: me, group: group, seen: seen)
                        .scaleEffect(x: 1, y: -1)
                        .onAppear {
                            if row.id == rows.first?.id, model.hasOlder { Task { await model.loadOlder() } }
                        }
                }
                if model.loadingOlder { ProgressView().padding(12).scaleEffect(x: 1, y: -1) }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
        .scaleEffect(x: 1, y: -1)
    }

    @ViewBuilder
    private func rowView(_ row: ChatFormat.Row, _ c: ChatColors, _ s: ChatStrings, me: String, group: Bool, seen: Int) -> some View {
        switch row {
        case .day(_, let label):
            Text(label).font(.system(size: 12)).foregroundColor(c.mutedText)
                .padding(.horizontal, 10).padding(.vertical, 3).background(Capsule().fill(c.surface))
                .frame(maxWidth: .infinity).padding(.vertical, 10)
        case .system(let m):
            Text(m.text(for: language)).font(.system(size: 12)).foregroundColor(c.mutedText)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, 10)
        case .message(let m, let first, let last):
            bubble(m, first: first, last: last, c, s, me: me, group: group, seen: m.seq == seen)
        }
    }

    private func bubble(_ m: ChatMessage, first: Bool, last: Bool, _ c: ChatColors, _ s: ChatStrings,
                        me: String, group: Bool, seen: Bool) -> some View {
        let mine = m.sender == me
        let deleted = m.isDeleted
        let fg = mine ? c.ownBubbleText : c.otherBubbleText
        let text = deleted ? s.deleted : m.text(for: language)
        let translated = !deleted && language != nil && m.translations[language!] != nil && m.language != language
        let meta = [m.isPinned && !deleted ? "📌" : nil, translated ? s.translate : nil, m.isEdited && !deleted ? s.edited : nil, ChatFormat.clock(m.createdAt)]
            .compactMap { $0 }.joined(separator: " · ")
        let shown = m.reactions.filter { !$0.value.isEmpty }.sorted { $0.key < $1.key }
        return HStack(alignment: .bottom, spacing: 8) {
            if mine { Spacer(minLength: 48) }
            if !mine {
                Group { if last { ChatAvatar(userId: m.sender, name: m.name, size: 32) } else { Color.clear } }
                    .frame(width: 32, height: 32)
            }
            VStack(alignment: mine ? .trailing : .leading, spacing: 2) {
                if group && first && !mine {
                    Text(m.name ?? ui.displayName(m.sender ?? "")).font(.system(size: 12)).foregroundColor(c.mutedText).padding(.leading, 4)
                }
                VStack(alignment: .leading, spacing: 4) {
                    if !deleted, let f = m.forwarded {
                        Text("↪ " + s.format(s.forwardedFrom, ["name": f.name ?? ui.displayName(f.sender ?? "")]))
                            .font(.system(size: 12)).italic().foregroundColor(mine ? Color.white.opacity(0.75) : c.mutedText)
                    }
                    if !deleted, let q = m.replyTo { quote(q, mine: mine, fg: fg, c, s) }
                    ForEach(m.attachments) { a in attachment(a, mine: mine, fg: fg, c) }
                    if !text.isEmpty {
                        (deleted ? Text(text).italic() : Text(text)).font(.system(size: c.fontSize)).foregroundColor(deleted ? c.mutedText : fg)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !deleted, let l = m.links.first { linkCard(l, mine: mine, fg: fg, c) }
                    Text(meta).font(.system(size: 11)).foregroundColor(mine && !deleted ? Color.white.opacity(0.75) : c.mutedText)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(
                    BubbleShape(radius: c.radius, mine: mine, first: first, last: last)
                        .fill(deleted ? Color.clear : (mine ? c.ownBubble : c.otherBubble))
                )
                .overlay(deleted ? BubbleShape(radius: c.radius, mine: mine, first: first, last: last).stroke(c.border) : nil)
                .fixedSize(horizontal: false, vertical: true)
                .contextMenu {
                    if !deleted { menu(m, mine: mine, s) }
                }
                if !shown.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(shown, id: \.key) { pair in
                            let reacted = pair.value.contains(me)
                            Button { Task { try? await model.toggleReaction(m.seq, emoji: pair.key) } } label: {
                                Text("\(pair.key) \(pair.value.count)").font(.system(size: 13)).foregroundColor(c.text)
                                    .padding(.horizontal, 8).padding(.vertical, 2)
                                    .background(Capsule().fill(reacted ? c.accent.opacity(0.13) : c.surface))
                                    .overlay(Capsule().stroke(reacted ? c.accent : c.border))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if seen { Text(s.seen).font(.system(size: 12)).foregroundColor(c.mutedText) }
            }
            .frame(maxWidth: 300, alignment: mine ? .trailing : .leading)
            if !mine { Spacer(minLength: 48) }
        }
        .padding(.top, first ? 8 : 2)
    }

    @ViewBuilder
    private func attachment(_ a: ChatAttachment, mine: Bool, fg: Color, _ c: ChatColors) -> some View {
        let url = a.url.flatMap(URL.init(string:))
        Button {
            if let open = onOpenAttachment { open(a) } else if let url = url { openURL(url) }
        } label: {
            if a.contentType.hasPrefix("image/"), let url = url {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { c.surface }
                    .frame(width: 220, height: 160).clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                Text("📎 \(a.name)").font(.system(size: 14)).foregroundColor(fg).lineLimit(1)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(mine ? Color.white.opacity(0.35) : c.border))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(a.name)
    }

    private func quote(_ q: ChatQuote, mine: Bool, fg: Color, _ c: ChatColors, _ s: ChatStrings) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(mine ? Color.white.opacity(0.6) : c.accent).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                if q.deleted {
                    Text(s.quoteDeleted).font(.system(size: 12)).italic().foregroundColor(fg.opacity(0.7))
                } else {
                    Text(q.name ?? ui.displayName(q.sender ?? "")).font(.system(size: 12, weight: .semibold))
                        .foregroundColor(mine ? fg : c.accent)
                    Text(q.text.isEmpty ? (q.attachment.map { "📎 \($0)" } ?? "") : q.text)
                        .font(.system(size: 13)).foregroundColor(fg.opacity(0.85)).lineLimit(2)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            Spacer(minLength: 0)
        }
        .background(RoundedRectangle(cornerRadius: 8).fill(mine ? Color.white.opacity(0.15) : c.surface))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityIdentifier("quote-\(q.seq)")
    }

    private func linkCard(_ l: ChatLinkPreview, mine: Bool, fg: Color, _ c: ChatColors) -> some View {
        Button {
            if let url = URL(string: l.url) { openURL(url) }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                if let img = l.image.flatMap(URL.init(string:)) {
                    AsyncImage(url: img) { $0.resizable().scaledToFill() } placeholder: { c.surface }
                        .frame(maxWidth: .infinity).frame(height: 120).clipped()
                }
                VStack(alignment: .leading, spacing: 2) {
                    if let site = l.site { Text(site).font(.system(size: 11)).foregroundColor(fg.opacity(0.7)).lineLimit(1) }
                    Text(l.title ?? l.url).font(.system(size: 13, weight: .semibold)).foregroundColor(fg).lineLimit(2)
                    if let d = l.description { Text(d).font(.system(size: 12)).foregroundColor(fg.opacity(0.8)).lineLimit(2) }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
            }
            .frame(maxWidth: 260, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(mine ? Color.white.opacity(0.15) : c.surface))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("link-card")
    }

    @Environment(\.openURL) private var openURLAction
    private func openURL(_ url: URL) { openURLAction(url) }

    @ViewBuilder
    private func menu(_ m: ChatMessage, mine: Bool, _ s: ChatStrings) -> some View {
        Menu(s.react) {
            ForEach(reactions, id: \.self) { e in
                Button(e) { Task { try? await model.toggleReaction(m.seq, emoji: e) } }
            }
        }
        if !model.closed {
            Button(s.reply) { editing = nil; replyTo = m }
        }
        if !m.text.isEmpty {
            Button(s.copy) { copy(m.text(for: language)) }
        }
        if let forward = onForward {
            Button(s.forward) { forward(m) }
        }
        if pins {
            Button(m.isPinned ? s.unpin : s.pin) { Task { try? await model.pin(m.seq, on: !m.isPinned) } }
        }
        if mine && m.forwarded == nil {
            Button(s.edit) { replyTo = nil; editing = m }
        }
        if let lang = language, m.language != lang, m.translations[lang] == nil {
            Button(s.translate) { Task { try? await model.translate(m.seq, language: lang) } }
        }
        if !mine {
            Button(s.report) {
                Task {
                    if (try? await client.report(model.conversationId, seq: m.seq)) != nil { flash(s.reported) }
                }
            }
        }
        if mine {
            if #available(iOS 15, macOS 12, *) {
                Button(s.delete, role: .destructive) { Task { try? await model.delete(m.seq) } }
            }
        }
    }

    private func flash(_ text: String) {
        notice = text
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if notice == text { notice = "" }
        }
    }

    private func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }

    private func upload(_ url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }
        let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        do {
            let a = try await client.upload(model.conversationId, name: url.lastPathComponent, contentType: type, data: data)
            try await model.send("", attachments: [a])
        } catch {}
    }
}

/// Searches one conversation's messages; `onSelect` gets the tapped result.
public struct ChatMessageSearch: View {
    @Environment(\.chatUI) private var ui
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var hits: [ChatMessage]?
    @State private var busy = false
    private let client: ChatClient
    private let conversationId: String
    private let onSelect: (ChatMessage) -> Void

    public init(client: ChatClient, conversationId: String, onSelect: @escaping (ChatMessage) -> Void = { _ in }) {
        self.client = client
        self.conversationId = conversationId
        self.onSelect = onSelect
    }

    public var body: some View {
        let c = ui.resolved(scheme)
        let s = ui.strings
        VStack(spacing: 0) {
            TextField(s.searchPlaceholder, text: $query, onCommit: run)
                .textFieldStyle(.plain).font(.system(size: c.fontSize)).foregroundColor(c.text)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 20).fill(c.surface))
                .padding(12)
                .accessibilityLabel(s.search).accessibilityIdentifier("chat-search")
            if busy { ProgressView().padding(8) }
            if let hits = hits, hits.isEmpty {
                Text(s.noResults).foregroundColor(c.mutedText).padding(16)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(hits ?? []) { m in
                        Button { onSelect(m) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(m.name ?? ui.displayName(m.sender ?? "")).font(.system(size: 13, weight: .semibold)).foregroundColor(c.text)
                                    Spacer()
                                    Text(ChatFormat.clock(m.createdAt)).font(.system(size: 12)).foregroundColor(c.mutedText)
                                }
                                Text(m.text).font(.system(size: 13)).foregroundColor(c.mutedText).lineLimit(2)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
            }
        }
        .background(c.background)
    }

    private func run() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { hits = nil; return }
        busy = true
        Task {
            hits = (try? await client.search(conversationId, query: q).messages) ?? []
            busy = false
        }
    }
}

/// A bubble with a small corner where a run by the same sender continues.
struct BubbleShape: Shape {
    var radius: CGFloat
    var mine: Bool
    var first: Bool
    var last: Bool

    func path(in rect: CGRect) -> Path {
        let small: CGFloat = 6
        let r = min(radius, rect.height / 2, rect.width / 2)
        let s = min(small, r)
        let tl = mine ? r : (first ? r : s)
        let bl = mine ? r : (last ? r : s)
        let tr = mine ? (first ? r : s) : r
        let br = mine ? (last ? r : s) : r
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + tl, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - tr, y: rect.minY + tr), radius: tr, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
        p.addArc(center: CGPoint(x: rect.maxX - br, y: rect.maxY - br), radius: br, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + bl, y: rect.maxY - bl), radius: bl, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + tl))
        p.addArc(center: CGPoint(x: rect.minX + tl, y: rect.minY + tl), radius: tl, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}
