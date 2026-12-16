# Hibira Push and Chat for iOS and macOS

This package has five libraries: `HibiraPush` for push notifications,
`HibiraChat` for the [Hibira Chat API](https://hibira.io/chat-api)
(see [Chat](#chat)), `HibiraChatUI`, ready-made SwiftUI chat screens
(see [Chat UI kit](#chat-ui-kit)), `HibiraWaitingRoom` for queueing inside
the app for a [Hibira waiting room](https://hibira.io/waiting-room) (see [Waiting room](#waiting-room)),
and `HibiraLiveChat`, your [Hibira Live Chat](https://hibira.io/live-chat) support chat
inside the app (see [Live Chat in your app](#live-chat-in-your-app)).

Swift client for [Hibira Push](https://hibira.io), the push notification
service of Hibira. Hibira Push speaks a Beams-compatible device API, and this
package is an MIT-licensed fork of `pusher/push-notifications-swift` 4.1.0
with the host made configurable.

- iOS 15 or macOS 12 and later.
- Delivery uses APNs. Upload your APNs `.p8` key in the Hibira portal (app
  page, Push notifications) and enable the Push Notifications capability in Xcode.

## Installation

Swift Package Manager only. In Xcode choose File > Add Package Dependencies
and enter `https://github.com/hibira-io/hibira-push-ios`, or in `Package.swift`:

```swift
.package(url: "https://github.com/hibira-io/hibira-push-ios", from: "1.5.0")
```

and add the `HibiraPush` product to your target.

## Usage

```swift
import HibiraPush

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        PushNotifications.shared.start(instanceId: "YOUR_INSTANCE_ID")
        PushNotifications.shared.registerForRemoteNotifications()
        try? PushNotifications.shared.addDeviceInterest(interest: "hello")
        return true
    }

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushNotifications.shared.registerDeviceToken(deviceToken)
    }

    func application(_ application: UIApplication,
                     didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        PushNotifications.shared.handleNotification(userInfo: userInfo)
        completionHandler(.noData)
    }
}
```

The instance ID is shown in the portal on the app's Push notifications card.

### Authenticated users

```swift
let tokenProvider = PushTokenProvider(authURL: "https://your-backend.example.com/push-auth") {
    AuthData(headers: ["Authorization": "Bearer \(sessionToken)"], queryParams: [:])
}

PushNotifications.shared.setUserId("user-1", tokenProvider: tokenProvider) { error in
    if let error = error { print(error) }
}
```

Your backend returns `{"token": "..."}`, made with `generateToken` from any
Beams-compatible server SDK and your Hibira secret key.

### Host

The SDK uses `https://api.hibira.io`. Self-hosted servers or another region can
set the host in Info.plist:

```xml
<key>HibiraPushEndpoint</key>
<string>https://push.example.com</string>
```

or in code, before `start`:

```swift
PushNotifications.shared.setEndpoint("https://push.example.com")
```

The value set in code wins over Info.plist.

### Tags and sessions (segments)

Segments in the Hibira portal target devices by tags and activity. After
`start`, the SDK reports a session each time the app comes to the foreground
after 30 minutes or more away (last active, session count, language, app
version). Set tags on the device with:

```swift
PushNotifications.shared.setTags(["plan": "pro", "trial": nil]) // nil deletes
```

### Journeys

A journey in the portal set to "When an event happens" starts when the app
reports that event:

```swift
PushNotifications.shared.track("purchase") // 1 to 64 letters, digits, _ . : -
```

### Live Activities

Your server can start, update and end Live Activities through Hibira (iOS
16.1+; starting by push needs iOS 17.2+). Track each `ActivityAttributes`
type once at launch, after `start`:

```swift
import ActivityKit
import HibiraPush

PushNotifications.shared.start(instanceId: "YOUR_INSTANCE_ID")
if #available(iOS 16.1, *) {
    HibiraLiveActivities.track(MatchAttributes.self)
}
```

The SDK sends Hibira the type's push-to-start token and each activity's
update token, and forgets an activity when it ends. Activities your app
starts itself need `pushType: .token`. Then, from your server:

```bash
curl -X POST https://api.hibira.io/publish_api/v1/instances/$INSTANCE_ID/live_activities \
  -H "Authorization: Bearer $HIBIRA_PUSH_SECRET_KEY" -H "Content-Type: application/json" \
  -d '{"event": "update", "activity_id": "<activity.id>", "content_state": {"score": "1-0"}}'
```

`start` takes `users` or `interests`, `attributes_type` (`MatchAttributes`),
`attributes`, `content_state` and an `alert`; `end` can set a
`dismissal_date`.

#### 中文摘要
在 App 啟動、呼叫 `start` 之後，對每個 `ActivityAttributes` 型別呼叫一次 `HibiraLiveActivities.track(型別.self)`，SDK 會把推播啟動 token（iOS 17.2 以上）和每個即時動態的更新 token 送給 Hibira，結束時自動移除。之後你的伺服器就能用 `/live_activities` API 對使用者或 interest 啟動即時動態，或用 `activity.id` 更新、結束它。

### In-app messages

Pop-ups and banners made in the portal (Push → In-app messages) or with the
API, shown inside your app. They don't need the notification permission.

```swift
func application(_ application: UIApplication, didFinishLaunchingWithOptions ...) -> Bool {
    PushNotifications.shared.start(instanceId: "YOUR_INSTANCE_ID")
    HibiraInApp.start(instanceId: "YOUR_INSTANCE_ID")
    return true
}

// Anywhere, for messages set to trigger("checkout"):
HibiraInApp.trigger("checkout")
```

- Messages load at each session; those set to "When the app opens" show then.
  One message per trigger, the highest priority that may show. How often
  (once, every session, or N times with hours between) is kept on the device;
  `HibiraInApp.resetFrequency()` forgets it.
- Before the device is registered, only messages for every device show.
- Buttons: web links and deep links open with `UIApplication.open`, tag
  buttons set a tag. Set `HibiraInApp.actionHandler = { message, button in ... return true }`
  to route a button yourself (return `true` to skip the default).
- Look: native modal, full screen, or a top or bottom banner that leaves the
  app usable; Dynamic Type, dark mode, Reduce Motion, VoiceOver (escape
  gesture closes it). `HibiraInApp.style = InAppStyle(accentColor: .systemPink)`.
- Views, clicks per button and dismissals show in the portal per message.

#### 中文摘要
`PushNotifications.shared.setTags` 設定裝置 tag；`track("purchase")` 回報事件，讓裝置進入設成「發生某個事件時」的旅程；SDK 會自動回報使用階段。`HibiraInApp.start` 後，App 內訊息會在開啟 App 或 `trigger("事件")` 時以原生彈窗、全螢幕或上下橫幅顯示，支援動態字級、深色模式與 VoiceOver，頻率記在裝置上。

## Chat

`HibiraChat` talks to the Chat API's user routes and keeps conversations
live. It has no dependencies: `ChatSocket` connects over
`URLSessionWebSocketTask`, signs in as the user and receives the `chat.*`
events on the user's channel. `ConversationModel` and
`ConversationListModel` are `ObservableObject`s for SwiftUI (or UIKit with
Combine).

Add the `HibiraChat` product of this package to your target
(`from: "1.2.0"`).

### Your server

The app needs two things from your backend, both signed with the app
secret, so the secret never ships in the app:

1. A **user token** for the HTTP calls: an HS256 JWT `{"sub": userId, "exp": ...}`
   (or one from the Chat API's `POST /apps/{app_id}/chat/tokens`).
2. A **user authentication endpoint** for the realtime connection, the same
   one `pusher.signin()` uses. With the Node `pusher` library:

```js
app.post('/chat/token', requireLogin, (req, res) => {
  const token = jwt.sign({ sub: req.user.id }, process.env.HIBIRA_SECRET,
    { algorithm: 'HS256', expiresIn: '1h' });
  res.json({ token });
});

app.post('/pusher/user-auth', requireLogin, (req, res) => {
  res.json(pusher.authenticateUser(req.body.socket_id, { id: req.user.id }));
});
```

Your server also creates conversations and adds members (`PUT
/apps/{app_id}/chat/conversations/{id}`); apps cannot.

### Usage

```swift
import HibiraChat
import SwiftUI

let chat = ChatClient(appId: "YOUR_APP_ID") { try await API.fetchChatToken() }
let socket = ChatSocket(key: "YOUR_APP_KEY", client: chat,
                        authenticator: ChatSocket.endpoint(
                            URL(string: "https://your-backend.example.com/pusher/user-auth")!,
                            headers: ["Authorization": "Bearer \(session)"]))
socket.connect()

struct RoomView: View {
    @StateObject var room: ConversationModel
    @State private var draft = ""

    var body: some View {
        List {
            if room.hasOlder {
                Button("Earlier messages") { Task { await room.loadOlder() } }
            }
            ForEach(room.messages) { m in
                Text(m.isDeleted ? "Message deleted" : "\(m.name ?? m.sender ?? ""): \(m.text)")
            }
            if !room.typing.isEmpty { Text("\(room.typing.sorted().joined(separator: ", ")) typing…") }
        }
        .safeAreaInset(edge: .bottom) {
            TextField("Message", text: $draft)
                .onChange(of: draft) { _ in room.userIsTyping() }
                .onSubmit { Task { try await room.send(draft); draft = "" } }
        }
        .onAppear { room.start() }
        .onDisappear { room.stop() }
        .task(id: room.lastSeq) { try? await room.markRead() }
    }
}

// RoomView(room: ConversationModel(client: chat, conversationId: "trip-1"))
// ConversationListModel(client: chat) lists the user's conversations with unread counts.
```

`ConversationModel` re-reads the newest messages each time the socket comes
back, so edits, deletes and reactions made while the app was offline show
up. `ChatClient` has every user route: `conversations`, `conversation`,
`messages` (`after`, `last`, `limit`), `search`, `send`, `edit`, `delete`,
`react`, `unreact`, `report`, `read`, `typing`, `translate`,
`setLanguage`, `me` and `upload` (straight to storage, up to 25 MB; send
the returned `ChatAttachment` in a message). Errors are `ChatError` with
the HTTP status.

**Replies, mentions, pins, forwards and link previews.**
`model.send(text, replyTo: 12, mentions: ["bob"])` quotes message 12
(`message.replyTo` is a `ChatQuote` that follows later edits and deletes)
and notifies Bob even when he only gets push. `model.pin(seq)` /
`model.pin(seq, on: false)` pin for everyone (50 per conversation,
`chat.pins(id)` lists them), `chat.forward(target, from:, seq:)` copies a
message and its files into another conversation (`message.forwarded` names
the original sender), and the server adds a preview of the first link to
`message.links` (`chat.send(..., linkPreview: false)` skips it).

**Translations.** Set the user's language once (`chat.setLanguage("ja")`)
and messages from others arrive translated a moment later
(`chat.message_updated`). `message.text(for: "ja")` gives the translation
when there is one, else the original text; `room.translate(seq, language: "ja")`
translates one message on request. Translation needs a Chat add-on on the
hosted service.

If your app already runs a Pusher client that signs in, skip `ChatSocket`
and pass the user's events to `chat.handleEvent(name:data:)`, then call
`chat.notifyLive()` after each reconnect.

Offline messages arrive as push notifications through `HibiraPush`,
registered under the same user ID (`setUserId`).

### 中文摘要

`HibiraChat` 是 Hibira Chat API 的 iOS / macOS 用戶端，沒有其他相依套件：`ChatClient` 呼叫使用者路由（對話、訊息紀錄、傳送、引用回覆、@提及、編輯、刪除、釘選、轉傳、連結預覽、表情回應、檢舉、已讀、輸入中、翻譯、使用者語言、附件上傳），`ChatSocket` 用 `URLSessionWebSocketTask` 連線並以使用者身分登入，收 `chat.*` 即時事件。`ConversationModel`（單一對話：訊息、往前翻頁、輸入中、已讀，重連後自動補齊）和 `ConversationListModel`（含未讀數的對話列表）是可直接給 SwiftUI 用的 `ObservableObject`。App 需要你的後端提供使用者 token（用 app secret 簽的 JWT）和使用者認證端點（`pusher.authenticateUser`）；建立對話、加成員仍由你的後端呼叫。

## Chat UI kit

`HibiraChatUI` puts ready-made SwiftUI screens on top of `HibiraChat`, so an
app gets a working chat with a few lines (iOS 15 / macOS 12, no other
dependencies):

- **`ConversationListView`**: the user's conversations, latest first, with
  avatar, title, last-message preview, time and unread badge; live, with
  pull to refresh and paging.
- **`ConversationView`**: one conversation: bubbles grouped by sender, day
  separators, older messages as the user scrolls up, "Seen" under your last
  read message, typing indicator, reaction chips, images and files (system
  file importer built in), edited/deleted states, quoted replies, link
  preview cards, forwarded labels, a pinned bar at the top, and a
  long-press menu to react, reply, copy, forward, pin, edit, delete,
  translate or report.
- **`ChatMessageSearch`**: searches one conversation; `onSelect` gets the hit.
- **`ChatComposer`**, **`ChatTypingIndicator`**, **`ChatAvatar`** and
  `ChatFormat` on their own, for custom layouts.
- **`.hibiraChatTheme(...)`**: `ChatColors.light` / `.dark` (follows the
  colour scheme by default) or your own, built-in strings in English,
  繁體中文, 简体中文, 日本語, 한국어, ไทย and Tiếng Việt, all replaceable.

Using an AI coding assistant? Add the [Hibira MCP server](https://hibira.io/mcp-server)
and ask: *"Add a chat tab with Hibira's SwiftUI chat UI kit, with a
user-token endpoint on my server."*

Add the `HibiraChatUI` product of this package (`from: "1.5.0"`), then:

```swift
import HibiraChat
import HibiraChatUI
import SwiftUI

struct ChatTab: View {
    let chat: ChatClient   // with a ChatSocket connected, as in Chat above

    var body: some View {
        NavigationView {
            ConversationListView(client: chat) { conversation in
                selected = conversation.id
            }
            .navigationTitle("Chats")
            .background(NavigationLink(isActive: .constant(selected != nil)) {
                ConversationView(client: chat, conversationId: selected ?? "", language: "zh-TW")
            } label: { EmptyView() })
        }
        .hibiraChatTheme(displayName: { users[$0]?.name ?? $0 },
                         avatarURL: { users[$0]?.photo })
    }
    @State private var selected: String?
}
```

Pass `colors: ChatColors.light` with your own `accent` to restyle, `strings:`
a copy of `ChatStrings.english` with changes to reword, and
`allowAttachments: false` to hide the file button. The list asks the server
for each conversation's last message (`include=last_message`);
`previews: false` skips it. Forward shows in the menu when you pass
`onForward: { message in pickTarget(message) }` (then call
`chat.forward(target, from: id, seq: message.seq)`); `pins: false` hides Pin
and the pinned bar.

### 中文摘要

`HibiraChatUI` 是現成的 SwiftUI 聊天畫面：`ConversationListView`（對話列表，含最後一則訊息預覽、時間、未讀數）與 `ConversationView`（訊息泡泡、日期分隔、往上捲載入更早訊息、已讀、輸入中、表情回應、圖片與檔案、引用回覆、連結預覽卡、轉傳標示、頂部釘選列，長按選單可回應／回覆／複製／轉傳／釘選／編輯／刪除／翻譯／檢舉），另有 `ChatMessageSearch` 搜尋單一對話。`.hibiraChatTheme(...)` 可設定淺色／深色、7 種語言字串、使用者名稱與頭像；不需要其他套件。

## Calls

`HibiraCalls` adds voice and video calls of up to 8 people to any Chat API
conversation, on top of `HibiraChat` and Google's WebRTC
([stasel/WebRTC](https://github.com/stasel/WebRTC)). Hibira keeps track of who
is in the call and runs the media servers, so you need no media server of your
own. Calls are on for every app that uses the Chat API; change them on the app's
Chat API tab in the Hibira console, or with
`PUT https://hibira.io/api/v1/apps/{app_id}/chat/calls/settings` and an API token.

Add the `HibiraCalls` product to your target, and `NSMicrophoneUsageDescription`
and `NSCameraUsageDescription` to your Info.plist.

```swift
import HibiraCalls
import HibiraChat
import WebRTC

// Ring the other members and join (video publishes the front camera):
let call = try await CallSession.start(client: chat, conversationId: "trip-1", video: true)

// Someone else's call: IncomingCallModel.ringing is set until it is answered or ends.
let incoming = IncomingCallModel(client: chat)
incoming.start()
// Answer:  let call = try await CallSession.join(client: chat, conversationId: c.conversationId, callId: c.id)
// Decline: try await incoming.decline()

// In the call (CallSession is an ObservableObject):
call.remoteVideoTracks[userId]?.add(videoView)  // an RTCMTLVideoView; audio plays by itself
call.localVideoTrack?.add(selfView)
call.setMuted(true)
call.setCamera(false)
await call.leave()                                // the call ends when fewer than two are left
```

`ChatClient` also has the call routes on their own (`startCall`, `activeCall`,
`joinCall`, `declineCall`, `leaveCall`, `callTracks`, `renegotiate`,
`callState`, `callHeartbeat`) and `chat.call` events in `callEvents`, for use
with another WebRTC library. Members get a push notification when a call rings
while the app is closed. Each plan includes a number of call minutes a month,
counted per participant.

### 中文摘要

`HibiraCalls` 讓 Chat API 的對話直接通話（語音或視訊，最多 8 人），以 `HibiraChat` 和 WebRTC 為基礎。`CallSession.start` 發起並加入、`CallSession.join` 接聽、`IncomingCallModel` 告訴你有誰打來；`remoteVideoTracks` 是其他人的畫面，聲音會自動播放。媒體伺服器由 Hibira 負責，通話預設開啟，可在 Hibira 主控台該 App 的 Chat API 分頁調整，或用 API 權杖呼叫 `PUT /api/v1/apps/{app_id}/chat/calls/settings`。每個方案每月含一定的通話分鐘數（以每位參與者計）。

## Waiting room

`HibiraWaitingRoom` queues the app for a [Hibira waiting room](https://hibira.io/guides/waiting-room)
before it calls an API the room protects, the same line web visitors join. It
has no other dependency. It follows the line live over the room's channel
(polling when the socket is down), trades the ticket for a pass on the app's
turn, and keeps the ticket so a restart doesn't lose the place.

Add the `HibiraWaitingRoom` product to your target, then:

```swift
import HibiraWaitingRoom
import SwiftUI

struct DropView: View {
    @StateObject private var line = WaitingRoom(key: "YOUR_APP_KEY", room: "spring-drop",
                                                store: UserDefaultsTicketStore())

    var body: some View {
        Group {
            switch line.state {
            case .joining: ProgressView()
            case let .waiting(position, _, eta, _):
                Text("You're number \(position)" + (eta.map { ", about \(Int($0.rounded(.up))) min" } ?? ""))
            case .draw: Text("Your place is drawn when the line opens.")
            case .turn: CheckoutView(line: line)
            case .closed: Text("This line has closed.")
            case let .failed(code, message, _): Text(message.isEmpty ? code : message)
            }
        }
        .onAppear { line.start() }
        .onDisappear { line.leave() }
    }
}
```

On the app's turn, send the pass with each call to the protected API:

```swift
var request = URLRequest(url: URL(string: "https://shop.example.com/api/checkout")!)
line.authorize(&request) // Cookie: hibira_wr_spring-drop=<pass>
```

The pass goes in the cookie `hibira_wr_<room>`, so the gates you already run
for the website (the Cloudflare, Fastly and Akamai templates, the Node, PHP,
Python and Go helpers) accept app calls with no change.
`WaitingRoom.passCookie(room:pass:)` gives the header value if you build
requests yourself.

**Access codes and invites.** Pass `code:` (an access code from the room's
settings, or a signed invite your server made) to skip the line or to get into
an invite-only room. A skip code ends in `.turn(..., priority: true)` right
away. In an invite-only room a missing or wrong code ends in
`.failed(code: "code_required" | "bad_code" | "code_expired" | "code_used_up", ...)`;
in an open room a wrong code still queues the app and sets `codeError`.

**One place per customer.** For rooms with that setting, pass `user:` (the
user token your server signs).

### 中文摘要

`HibiraWaitingRoom` 讓 iOS / macOS App 在呼叫受等候室保護的 API 前先排隊，和網站訪客排同一條隊，沒有其他相依套件。`WaitingRoom` 是可直接給 SwiftUI 用的 `ObservableObject`：透過房間頻道即時更新順位（斷線時改為輪詢），輪到時用票券換通行證，票券存在 `UserDefaultsTicketStore`，App 重開不會掉位置。輪到後用 `authorize(&request)` 把通行證放進 `hibira_wr_<room>` cookie，網站現有的 Cloudflare、Fastly、Akamai 範本與各語言伺服器端驗證不用改。`code:` 可帶存取碼或伺服器簽的邀請：插隊碼直接輪到（`priority: true`），僅限邀請的房間沒有或碼錯會回 `.failed`，開放的房間碼錯仍會排隊並設定 `codeError`。

## Live Chat in your app

`HibiraLiveChat` shows your [Hibira Live Chat](https://hibira.io/live-chat)
workspace's chat full screen inside the app: the same AI assistant, team inbox,
business hours, help articles, photos and files, and look as the website widget.
Conversations carry on between launches. It has no other dependency.

1. In Live Chat › Mobile apps, add the app's bundle ID (`com.example.shop`).
   Each app counts as one site of your plan.
2. Add the `HibiraLiveChat` product to your target, then:

```swift
import HibiraLiveChat
import SwiftUI

struct HelpButton: View {
    @State private var chat = false

    var body: some View {
        Button("Chat with us") { chat = true }
            .fullScreenCover(isPresented: $chat) {
                LiveChatView(LiveChatOptions(workspace: "ws_...", screen: "orders")) { event in
                    if event == .close { chat = false }
                }
            }
    }
}
```

UIKit: `HibiraLiveChat.present(LiveChatOptions(workspace: "ws_..."), from: self)`.

| Option | |
| --- | --- |
| `workspace` | The workspace ID (Live Chat › Widget). |
| `appID` | The bundle ID listed in Mobile apps; `Bundle.main.bundleIdentifier` by default. |
| `user` | `LiveChatUser(id:hash:name:email:)` for a signed-in user. `hash` is HMAC-SHA256 of the ID with the workspace's identity secret, made on your server (Live Chat › Widget › Verified visitors). |
| `name`, `email` | A guest's details, when the app knows them. |
| `screen` | The screen that opened the chat; the team sees `app://<bundle ID>/<screen>`. |
| `topic` | `"sales"` marks a new conversation as a sales inquiry. |
| `language`, `color` | Override the device language and the workspace colour. |

`onEvent` gets `.ready`, `.close` and `.message(name:text:)` when the team
writes while the chat is open. Links in messages open in the system browser.
Guide: [hibira.io/guides/live-chat-mobile](https://hibira.io/guides/live-chat-mobile).

### 中文摘要

`HibiraLiveChat` 在 App 內以全螢幕顯示 Hibira Live Chat，AI 助理、客服收件匣、營業時間和外觀都跟網站上的小工具一樣，重新開啟 App 時對話會延續。先在 Live Chat › Mobile apps 加入 App 的 bundle ID（每個 App 算方案裡的一個網站），再用 SwiftUI 的 `LiveChatView` 或 UIKit 的 `HibiraLiveChat.present` 開啟。已登入的使用者可帶 `LiveChatUser`，hash 由你的伺服器用身分密鑰產生。

## Moving from the Beams Swift SDK

| Before | After |
|---|---|
| `https://github.com/pusher/push-notifications-swift` | `https://github.com/hibira-io/hibira-push-ios` |
| `import PushNotifications` | `import HibiraPush` |
| `BeamsTokenProvider` | `PushTokenProvider` |
| `PusherAlreadyRegisteredError` | `AlreadyRegisteredError` |

`PushNotifications`, `PushNotifications.shared` and the delegate protocols keep
their names. Devices register again on first start with the new SDK.

## Testing

```sh
swift test
```

The unit tests run on macOS. The upstream integration tests needed live
instances and are not included.

## License

MIT. See [LICENSE](LICENSE). Based on
[pusher/push-notifications-swift](https://github.com/pusher/push-notifications-swift),
Copyright (c) 2017 Pusher.
