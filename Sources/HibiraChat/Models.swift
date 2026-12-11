import Foundation

/// A member of a conversation and how far they have read.
public struct ChatMember: Codable, Hashable, Sendable {
    public var userId: String
    public var readSeq: Int
    public var role: String?

    enum CodingKeys: String, CodingKey {
        case userId = "user_id", readSeq = "read_seq", role
    }

    public init(userId: String, readSeq: Int = 0, role: String? = nil) {
        self.userId = userId
        self.readSeq = readSeq
        self.role = role
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = try c.decode(String.self, forKey: .userId)
        readSeq = try c.decodeIfPresent(Int.self, forKey: .readSeq) ?? 0
        role = try c.decodeIfPresent(String.self, forKey: .role).flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// A conversation of the Chat API.
public struct ChatConversation: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String?
    public var metadata: [String: JSONValue]
    public var members: [ChatMember]
    public var lastSeq: Int
    public var createdAt: String?
    public var updatedAt: String?
    /// In conversation lists: messages after the user's read_seq that are not system messages.
    public var unread: Int?
    /// In lists asked with previews: the newest message the user may see.
    public var lastMessage: ChatMessage?

    enum CodingKeys: String, CodingKey {
        case id, name, metadata, members, unread
        case lastSeq = "last_seq", createdAt = "created_at", updatedAt = "updated_at", lastMessage = "last_message"
    }

    public init(id: String, name: String? = nil, metadata: [String: JSONValue] = [:], members: [ChatMember] = [],
                lastSeq: Int = 0, createdAt: String? = nil, updatedAt: String? = nil, unread: Int? = nil,
                lastMessage: ChatMessage? = nil) {
        self.id = id
        self.name = name
        self.metadata = metadata
        self.members = members
        self.lastSeq = lastSeq
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.unread = unread
        self.lastMessage = lastMessage
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name).flatMap { $0.isEmpty ? nil : $0 }
        metadata = try c.decodeIfPresent([String: JSONValue].self, forKey: .metadata) ?? [:]
        members = try c.decodeIfPresent([ChatMember].self, forKey: .members) ?? []
        lastSeq = try c.decodeIfPresent(Int.self, forKey: .lastSeq) ?? 0
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
        unread = try c.decodeIfPresent(Int.self, forKey: .unread)
        lastMessage = try c.decodeIfPresent(ChatMessage.self, forKey: .lastMessage)
    }

    /// How far `userId` has read, or 0.
    public func readSeq(of userId: String) -> Int {
        members.first { $0.userId == userId }?.readSeq ?? 0
    }
}

/// A file attached to a message. `url` downloads it for an hour.
public struct ChatAttachment: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var contentType: String
    public var size: Int?
    public var url: String?

    enum CodingKeys: String, CodingKey {
        case id, name, size, url, contentType = "content_type"
    }

    public init(id: String, name: String, contentType: String, size: Int? = nil, url: String? = nil) {
        self.id = id
        self.name = name
        self.contentType = contentType
        self.size = size
        self.url = url
    }
}

/// A stored message. A changed message keeps its `seq`.
public struct ChatMessage: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var seq: Int
    /// The sender's user ID; nil for system messages.
    public var sender: String?
    public var name: String?
    /// "text", or "system" for messages your server posts about the conversation.
    public var kind: String
    public var text: String
    public var metadata: [String: JSONValue]
    public var createdAt: String?
    public var editedAt: String?
    public var deletedAt: String?
    /// Each emoji and the members who reacted, in order.
    public var reactions: [String: [String]]
    public var attachments: [ChatAttachment]
    /// The roles this message is limited to (internal notes), if any.
    public var visibleTo: [String]
    /// The language `text` was written in, when the app sets users' languages.
    public var language: String?
    /// `text` translated, by BCP 47 language tag.
    public var translations: [String: String]
    /// The message this one quotes, as that message is now.
    public var replyTo: ChatQuote?
    /// Members the message mentions.
    public var mentions: [String]
    /// Set while the message is pinned.
    public var pinnedAt: String?
    public var pinnedBy: String?
    /// Set on a forwarded copy: who wrote the original.
    public var forwarded: ChatForwarded?
    /// A preview of the first link in `text`.
    public var links: [ChatLinkPreview]

    /// The text to show a reader of `lang`: its translation when there is one, else `text`.
    public func text(for lang: String?) -> String {
        guard let lang = lang else { return text }
        return translations[lang] ?? text
    }

    public var isSystem: Bool { kind == "system" }
    public var isDeleted: Bool { deletedAt != nil }
    public var isEdited: Bool { editedAt != nil }
    public var isPinned: Bool { pinnedAt != nil }

    enum CodingKeys: String, CodingKey {
        case id, seq, sender, name, kind, text, metadata, reactions, attachments
        case createdAt = "created_at", editedAt = "edited_at", deletedAt = "deleted_at", visibleTo = "visible_to"
        case language, translations, mentions, forwarded, links
        case replyTo = "reply_to", pinnedAt = "pinned_at", pinnedBy = "pinned_by"
    }

    public init(id: String, seq: Int, sender: String? = nil, name: String? = nil, kind: String = "text", text: String = "",
                metadata: [String: JSONValue] = [:], createdAt: String? = nil, editedAt: String? = nil, deletedAt: String? = nil,
                reactions: [String: [String]] = [:], attachments: [ChatAttachment] = [], visibleTo: [String] = [],
                language: String? = nil, translations: [String: String] = [:], replyTo: ChatQuote? = nil,
                mentions: [String] = [], pinnedAt: String? = nil, pinnedBy: String? = nil,
                forwarded: ChatForwarded? = nil, links: [ChatLinkPreview] = []) {
        self.id = id
        self.seq = seq
        self.sender = sender
        self.name = name
        self.kind = kind
        self.text = text
        self.metadata = metadata
        self.createdAt = createdAt
        self.editedAt = editedAt
        self.deletedAt = deletedAt
        self.reactions = reactions
        self.attachments = attachments
        self.visibleTo = visibleTo
        self.language = language
        self.translations = translations
        self.replyTo = replyTo
        self.mentions = mentions
        self.pinnedAt = pinnedAt
        self.pinnedBy = pinnedBy
        self.forwarded = forwarded
        self.links = links
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func opt(_ key: CodingKeys) throws -> String? {
            try c.decodeIfPresent(String.self, forKey: key).flatMap { $0.isEmpty ? nil : $0 }
        }
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        seq = try c.decode(Int.self, forKey: .seq)
        sender = try opt(.sender)
        name = try opt(.name)
        kind = try opt(.kind) ?? "text"
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        metadata = try c.decodeIfPresent([String: JSONValue].self, forKey: .metadata) ?? [:]
        createdAt = try opt(.createdAt)
        editedAt = try opt(.editedAt)
        deletedAt = try opt(.deletedAt)
        reactions = try c.decodeIfPresent([String: [String]].self, forKey: .reactions) ?? [:]
        attachments = try c.decodeIfPresent([ChatAttachment].self, forKey: .attachments) ?? []
        visibleTo = try c.decodeIfPresent([String].self, forKey: .visibleTo) ?? []
        language = try opt(.language)
        translations = try c.decodeIfPresent([String: String].self, forKey: .translations) ?? [:]
        replyTo = try c.decodeIfPresent(ChatQuote.self, forKey: .replyTo)
        mentions = try c.decodeIfPresent([String].self, forKey: .mentions) ?? []
        pinnedAt = try opt(.pinnedAt)
        pinnedBy = try opt(.pinnedBy)
        forwarded = try c.decodeIfPresent(ChatForwarded.self, forKey: .forwarded)
        links = try c.decodeIfPresent([ChatLinkPreview].self, forKey: .links) ?? []
    }
}

/// The quoted message of a reply: `text` is its first 200 characters.
public struct ChatQuote: Codable, Hashable, Sendable {
    public var seq: Int
    public var id: String?
    public var sender: String?
    public var name: String?
    public var text: String
    /// The first file's name, when the quoted message had files.
    public var attachment: String?
    public var contentType: String?
    /// The quoted message was deleted.
    public var deleted: Bool

    enum CodingKeys: String, CodingKey {
        case seq, id, sender, name, text, attachment, deleted, contentType = "content_type"
    }

    public init(seq: Int, id: String? = nil, sender: String? = nil, name: String? = nil, text: String = "",
                attachment: String? = nil, contentType: String? = nil, deleted: Bool = false) {
        self.seq = seq
        self.id = id
        self.sender = sender
        self.name = name
        self.text = text
        self.attachment = attachment
        self.contentType = contentType
        self.deleted = deleted
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func opt(_ key: CodingKeys) throws -> String? {
            try c.decodeIfPresent(String.self, forKey: key).flatMap { $0.isEmpty ? nil : $0 }
        }
        seq = try c.decodeIfPresent(Int.self, forKey: .seq) ?? 0
        id = try opt(.id)
        sender = try opt(.sender)
        name = try opt(.name)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        attachment = try opt(.attachment)
        contentType = try opt(.contentType)
        deleted = try c.decodeIfPresent(Bool.self, forKey: .deleted) ?? false
    }
}

/// Who wrote the original of a forwarded message.
public struct ChatForwarded: Codable, Hashable, Sendable {
    public var sender: String?
    public var name: String?

    public init(sender: String? = nil, name: String? = nil) {
        self.sender = sender
        self.name = name
    }
}

/// A preview of a link, read by the server. `image` is https.
public struct ChatLinkPreview: Codable, Hashable, Sendable {
    public var url: String
    public var title: String?
    public var description: String?
    public var image: String?
    public var site: String?

    public init(url: String, title: String? = nil, description: String? = nil, image: String? = nil, site: String? = nil) {
        self.url = url
        self.title = title
        self.description = description
        self.image = image
        self.site = site
    }
}

/// A message someone reported.
public struct ChatReport: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var conversationId: String
    public var seq: Int
    public var reportedBy: String
    public var reason: String
    public var message: ChatMessage?

    enum CodingKeys: String, CodingKey {
        case id, seq, reason, message
        case conversationId = "conversation_id", reportedBy = "reported_by"
    }
}

/// A page of the user's conversations, latest activity first. Pass `next` as `before` for the next page.
public struct ChatConversationPage: Sendable {
    public var conversations: [ChatConversation]
    public var next: String
}

/// Messages, oldest first, and the conversation's newest sequence number.
public struct ChatMessagePage: Sendable {
    public var messages: [ChatMessage]
    public var lastSeq: Int
}

/// Search results, newest first. Pass `next` as `before` for more.
public struct ChatSearchPage: Sendable {
    public var messages: [ChatMessage]
    public var next: String
}

/// The answer to a send: the stored message, and how many members were pushed.
public struct ChatSendResult: Sendable {
    public var message: ChatMessage
    public var pushedUsers: Int?
    public var pushError: String?
}

/// An error answered by the Chat API, with its HTTP status (0 when the request did not reach it).
public struct ChatError: Error, LocalizedError, Sendable {
    public var status: Int
    public var message: String

    public init(status: Int, message: String) {
        self.status = status
        self.message = message
    }

    public var errorDescription: String? { message }
}
