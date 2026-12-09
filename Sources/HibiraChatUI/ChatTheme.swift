import SwiftUI

/// The colours and shapes of the chat UI. Start from `.light` or `.dark`.
public struct ChatColors: Equatable {
    public var accent: Color
    public var onAccent: Color
    public var background: Color
    public var surface: Color
    public var text: Color
    public var mutedText: Color
    public var border: Color
    public var ownBubble: Color
    public var ownBubbleText: Color
    public var otherBubble: Color
    public var otherBubbleText: Color
    public var danger: Color
    public var radius: CGFloat
    public var fontSize: CGFloat

    public init(accent: Color, onAccent: Color, background: Color, surface: Color, text: Color, mutedText: Color,
                border: Color, ownBubble: Color, ownBubbleText: Color, otherBubble: Color, otherBubbleText: Color,
                danger: Color, radius: CGFloat = 18, fontSize: CGFloat = 16) {
        self.accent = accent
        self.onAccent = onAccent
        self.background = background
        self.surface = surface
        self.text = text
        self.mutedText = mutedText
        self.border = border
        self.ownBubble = ownBubble
        self.ownBubbleText = ownBubbleText
        self.otherBubble = otherBubble
        self.otherBubbleText = otherBubbleText
        self.danger = danger
        self.radius = radius
        self.fontSize = fontSize
    }

    /// The default light colours (the same values as the other Hibira Chat UI kits).
    public static let light = ChatColors(
        accent: Color(chatHex: 0x2F6FED), onAccent: .white, background: .white, surface: Color(chatHex: 0xF2F3F5),
        text: Color(chatHex: 0x16181D), mutedText: Color(chatHex: 0x6B7280), border: Color(chatHex: 0xE5E7EB),
        ownBubble: Color(chatHex: 0x2F6FED), ownBubbleText: .white, otherBubble: Color(chatHex: 0xF2F3F5),
        otherBubbleText: Color(chatHex: 0x16181D), danger: Color(chatHex: 0xD93036))

    /// The default dark colours.
    public static let dark = ChatColors(
        accent: Color(chatHex: 0x5B8CFF), onAccent: .white, background: Color(chatHex: 0x0F1115), surface: Color(chatHex: 0x1C1F26),
        text: Color(chatHex: 0xF3F4F6), mutedText: Color(chatHex: 0x9CA3AF), border: Color(chatHex: 0x2A2E37),
        ownBubble: Color(chatHex: 0x3A6FF0), ownBubbleText: .white, otherBubble: Color(chatHex: 0x1C1F26),
        otherBubbleText: Color(chatHex: 0xF3F4F6), danger: Color(chatHex: 0xFF6369))
}

extension Color {
    /// A colour from 0xRRGGBB.
    init(chatHex hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// Theme, strings and how users are shown, read by every chat view.
public struct ChatUIConfig {
    /// nil: `.light` or `.dark` following the colour scheme.
    public var colors: ChatColors?
    public var strings: ChatStrings
    /// A BCP 47 tag.
    public var locale: String?
    public var displayName: (String) -> String
    public var avatarURL: (String) -> URL?

    public init(colors: ChatColors? = nil, locale: String? = Locale.preferredLanguages.first,
                strings: ChatStrings? = nil, displayName: @escaping (String) -> String = { $0 },
                avatarURL: @escaping (String) -> URL? = { _ in nil }) {
        self.colors = colors
        self.locale = locale
        self.strings = strings ?? ChatStrings.forLocale(locale)
        self.displayName = displayName
        self.avatarURL = avatarURL
    }
}

private struct ChatUIKey: EnvironmentKey {
    static let defaultValue = ChatUIConfig()
}

public extension EnvironmentValues {
    var chatUI: ChatUIConfig {
        get { self[ChatUIKey.self] }
        set { self[ChatUIKey.self] = newValue }
    }
}

public extension View {
    /// Sets the look and words of the chat views inside.
    ///
    /// - Parameters:
    ///   - colors: `.light` / `.dark` by default, following the colour scheme.
    ///   - locale: picks the built-in strings (en, zh-TW, zh-CN, ja, ko, th, vi).
    ///   - strings: replaces them.
    ///   - displayName: how a user ID is shown (your own user data).
    ///   - avatarURL: a picture for a user ID, or nil for initials.
    func hibiraChatTheme(colors: ChatColors? = nil, locale: String? = Locale.preferredLanguages.first,
                         strings: ChatStrings? = nil, displayName: @escaping (String) -> String = { $0 },
                         avatarURL: @escaping (String) -> URL? = { _ in nil }) -> some View {
        environment(\.chatUI, ChatUIConfig(colors: colors, locale: locale, strings: strings,
                                           displayName: displayName, avatarURL: avatarURL))
    }
}

extension ChatUIConfig {
    func resolved(_ scheme: ColorScheme) -> ChatColors {
        colors ?? (scheme == .dark ? .dark : .light)
    }
}
