# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](http://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](http://semver.org/spec/v2.0.0.html).

## [1.5.0] - Unreleased

### Added
- Chat: quoted replies (`send(replyTo:)`, `ChatMessage.replyTo` as a
  `ChatQuote`), mentions (`mentions:`, push even to offline members), pins
  (`pin` / `unpin` / `pins`, `ConversationModel.pin(_:on:)`), forwarding
  (`forward(_:from:seq:)`, `ChatMessage.forwarded`) and link previews
  (`ChatMessage.links`, `linkPreview: false` to skip).
- Chat UI kit: quote in the bubble and a "Replying to" bar in the composer,
  link preview cards, forwarded label, pinned bar, Reply / Forward / Pin /
  Unpin in the long-press menu (`onForward`, `pins` on `ConversationView`),
  `ChatMessageSearch`, `ChatFormat.mergePins`, and 11 new strings in all 7
  languages.

## [1.4.0] - 2026-12-10

### Added
- The `HibiraLiveChat` library: `LiveChatView` (SwiftUI) and
  `LiveChatViewController` / `HibiraLiveChat.present` (UIKit) show a Hibira
  Live Chat workspace's chat full screen in the app, with verified users
  (`LiveChatUser`), guest name and email, the screen that opened it, topic,
  language and colour, and `.ready` / `.close` / `.message` events. Links open
  in the system browser.
- Push: in-app messages (`HibiraInApp.start`, `trigger`, `stop`,
  `resetFrequency`, `actionHandler`, `style`): native modal, full screen and
  top or bottom banners made in the Hibira portal, with per-device frequency,
  translations, Dynamic Type, dark mode, VoiceOver and view, click and
  dismiss reports.
- Push: `PushNotifications.shared.setTags` and automatic session reports for
  segments.
- Push: `PushNotifications.shared.track(_:)` reports an event that can start a
  journey.
- Push: `HibiraLiveActivities.track(_:)` sends Live Activity push-to-start
  and update tokens, so Hibira can start, update and end Live Activities.
- The `HibiraWaitingRoom` library: `WaitingRoom` (an `ObservableObject`) queues
  the app for a Hibira waiting room, follows the line live with polling as a
  fallback, trades the ticket for a pass, and keeps the ticket in a
  `TicketStore` (`UserDefaultsTicketStore`). `authorize(_:)` and
  `passCookie(room:pass:)` send the pass as the `hibira_wr_<room>` cookie that
  existing gates read. Access codes and signed invites (`code:`) skip the line
  or open invite-only rooms.
- The `HibiraChatUI` library: a SwiftUI chat UI kit. `ConversationListView`
  (previews, times, unread badges) and `ConversationView` (grouped bubbles,
  day separators, history paging, Seen, typing, reactions, images and files,
  edit/delete/translate/report from a long press), plus `ChatComposer`,
  `ChatTypingIndicator`, `ChatAvatar`, `ChatFormat` and `.hibiraChatTheme`
  (light/dark colours, strings in 7 languages).
- `HibiraChat`: `conversations(previews: true)` and
  `ConversationListModel(client:previews: true)` return and keep live each
  conversation's `lastMessage` (needs the server's `include=last_message`).
- The `HibiraCalls` library: voice and video calls in Chat API conversations with
  WebRTC (`CallSession.start` / `join`, mute, camera, leave, remote video tracks).
- `HibiraChat`: the call routes on `ChatClient` (`startCall`, `activeCall`, `joinCall`,
  `declineCall`, `leaveCall`, `callTracks`, `closeCallTracks`, `renegotiate`, `callState`,
  `callHeartbeat`), `chat.call` events in `callEvents` / `callEventStream()`, and
  `IncomingCallModel` for the ringing screen.

## [1.3.0] - 2026-11-24

### Changed
- HibiraPush: the default endpoint is now `https://api.hibira.io`, Hibira's API host.
  `https://ws.hibira.io` keeps working, so existing apps need no change.

### Fixed
- HibiraPush now reports its own version in the device metadata (1.2.0 still said 1.1.0).

## [1.2.0] - 2026-11-16

### Added
- The `HibiraChat` library: a client for the Hibira Chat API's user routes,
  `ChatSocket` for live `chat.*` events after `pusher:signin` (no other
  dependency), and `ConversationModel` / `ConversationListModel`
  (`ObservableObject`s) for a conversation and the user's conversations with unread counts.
- Translations: `ChatMessage.language`, `translations` and `text(for:)`,
  `ChatClient.translate`, `setLanguage` and `me`.

## [1.1.0] - 2026-10-25

### Changed
- The default endpoint is now `https://ws.hibira.io`. `https://ws.hikibi.io` keeps
  working, so apps on 1.0.0 need no change.

### Removed
- The pre-rename Info.plist key `HikibiPushEndpoint`; use `HibiraPushEndpoint`.

## [1.0.0] - 2026-10-24

First release of the Hibira fork of `pusher/push-notifications-swift` 4.1.0.

### Changed
- The Swift package and module are `HibiraPush`.
- `BeamsTokenProvider` is `PushTokenProvider`, `PusherAlreadyRegisteredError` is `AlreadyRegisteredError`.
- The SDK talks to `https://ws.hikibi.io` by default. Set another host with
  `PushNotifications.shared.setEndpoint(_:)` or the `HibiraPushEndpoint` Info.plist key
  (`HikibiPushEndpoint`, from before the Hikibi → Hibira rename, is read too).
- Distributed through Swift Package Manager only.

The entries below are from the upstream project.

## [4.1.0](https://github.com/pusher/push-notifications-swift/compare/4.0.0...4.1.0)

## Changed

- **Breaking:** Raised the minimum supported OS versions to iOS 15.0 and macOS 12.0 (from iOS 10.0 and macOS 10.10), required to build under Xcode 27. Apps still targeting older OS versions should pin to `4.0.0` or earlier.

## [4.0.0](https://github.com/pusher/push-notifications-swift/compare/3.0.4...4.0.0)

## Removed

- `MD5(_ input:)` method from the public API
- `DeviceStateStore`, `InstanceDeviceStateStore`, `JustDont`, `Metadata` and `WithInfiniteExpBackoff` types from the public API
**NOTE:** These types and methods were included in the public API by mistake, their removal should have no effect on end users or require any code changes

## [3.0.4](https://github.com/pusher/push-notifications-swift/compare/3.0.3...3.0.4)

## Fixed
- Allow `clearAllState` and `stop` to be called whenever without crashing

## [3.0.3](https://github.com/pusher/push-notifications-swift/compare/3.0.2...3.0.3)

## Fixed

- Ensure all public methods are accessible with objective-c

## [3.0.2](https://github.com/pusher/push-notifications-swift/compare/3.0.1...3.0.2)

## Added

- Support for Swift Package Manager.

## Fixed

- Issue that caused the project not to compile in Xcode 10.

## [3.0.1](https://github.com/pusher/push-notifications-swift/compare/3.0.0...3.0.1)

## Fixed

- Allow register for remote notifications to be called from the static push notifications.


## [3.0.0](https://github.com/pusher/push-notifications-swift/compare/2.1.2...3.0.0)

## Added

- Support for multiple instances in the same application.

## [2.1.2](https://github.com/pusher/push-notifications-swift/compare/2.1.1...2.1.2) - 2019-06-10

## Fixed

- Issue when attempting to remove an element from an empty collection.

## [2.1.1](https://github.com/pusher/push-notifications-swift/compare/2.1.0...2.1.1) - 2019-06-08

## Fixed

- Bug when persisting operations to the file.

## [2.1.0](https://github.com/pusher/push-notifications-swift/compare/2.0.2...2.1.0) - 2019-06-04

## Added

- Robuster synchronization logic.

## [2.0.2](https://github.com/pusher/push-notifications-swift/compare/2.0.1...2.0.2) - 2019-05-29

## Added

- Support for macOS versions:

  - `10.10`
  - `10.11`

## [2.0.1](https://github.com/pusher/push-notifications-swift/compare/2.0.0...2.0.1) - 2019-05-28

## Changed

- Improve cases when a warning message is displayed.

## [2.0.0](https://github.com/pusher/push-notifications-swift/compare/1.3.0...2.0.0) - 2019-04-12

## Added

- Performance and reliability improvements.

## Changed

- Simplified completion handlers:

  - `registerDeviceToken(_ deviceToken:, completion:)` to `func registerDeviceToken(_ deviceToken:)`
  - `addDeviceInterest(interest:, completion:)` to `func addDeviceInterest(interest:)`
  - `setDeviceInterests(interests:, completion:)` to `func setDeviceInterests(interests:)`
  - `removeDeviceInterest(interest:, completion:)` to `func removeDeviceInterest(interest:)`
  - `stop(completion: @escaping (Error?) -> Void)` to `func stop(completion: @escaping () -> Void)`
  - `clearDeviceInterests(completion:)` to `func clearDeviceInterests()`
  - `clearAllState(completion: @escaping (Error?) -> Void)` to `clearAllState(completion: @escaping () -> Void)`

## Removed

- Removed deprecated methods:

  - `subscribe(interest:, completion:)`
  - `setSubscriptions(interests:, completion:)`
  - `unsubscribe(interest: String, completion:)`
  - `unsubscribeAll(completion:)`
  - `getInterests()`
  - `interestsSetDidChange(interests:)`

- We no longer support macOS versions:

  - `10.10`
  - `10.11`

## [1.3.0](https://github.com/pusher/push-notifications-swift/compare/1.3.0-beta.1...1.3.0) - 2019-03-25

## Added

- Add optional `userId` to the event type payload.

## [1.3.0-beta.1](https://github.com/pusher/push-notifications-swift/compare/1.2.1...1.3.0-beta.1) - 2019-02-21

## Added

- Return '.ShouldProcess' if push notification payload contains customer provided 'data' and application is in foreground.

## [1.2.1](https://github.com/pusher/push-notifications-swift/compare/1.2.0...1.2.1) - 2019-02-20

## Added

- Call completion handler if device id is already present.

## [1.2.0](https://github.com/pusher/push-notifications-swift/compare/1.1.0...1.2.0) - 2019-02-06

## Added

- A secure method to directly target a notification to an [authenticated user](https://docs.pusher.com/beams/concepts/authenticated-users) in your application.

## [1.1.0](https://github.com/pusher/push-notifications-swift/compare/1.0.1...1.1.0) - 2018-09-20

## Added

- Compatibility with Xcode 10.0

## [1.0.1](https://github.com/pusher/push-notifications-swift/compare/1.0.0...1.0.1) - 2018-08-22

## Changed

- Minor internal improvements.

## [1.0.0](https://github.com/pusher/push-notifications-swift/compare/0.10.11...1.0.0) - 2018-07-31

- General availability (GA) release.

## [0.10.12](https://github.com/pusher/push-notifications-swift/compare/0.10.11...0.10.12) - 2018-07-17

### Added

- Optimized sync strategy (sync only if interests change).

## [0.10.11](https://github.com/pusher/push-notifications-swift/compare/0.10.10...0.10.11) - 2018-07-04

### Added

- Retry strategy with exponential backoff - if the HTTP request fails, SDK will retry that request.
- Improved thread safeness.

## [0.10.10](https://github.com/pusher/push-notifications-swift/compare/0.10.9...0.10.10) - 2018-06-25

### Added

- `interestsSetDidChange(interests:)` will be called when interests set changes.

## [0.10.9](https://github.com/pusher/push-notifications-swift/compare/0.10.8...0.10.9) - 2018-06-18

### Fixed

- Synchronization logic of the `subscribe` method.

## [0.10.8](https://github.com/pusher/push-notifications-swift/compare/0.10.7...0.10.8) - 2018-06-13

### Added

- Migration mechanism that syncs interests from Push Notifications BETA service to Pusher Beams.

## [0.10.7](https://github.com/pusher/push-notifications-swift/compare/0.10.6...0.10.7) - 2018-04-24

### Added

- Applied recommended settings by Xcode 9.3 to the example projects.
- Ability to ignore Pusher related remote notifications. PR: [#60](https://github.com/pusher/push-notifications-swift/pull/60)

## [0.10.6](https://github.com/pusher/push-notifications-swift/compare/0.10.5...0.10.6) - 2018-04-04

### Added

- `X-Pusher-Library` HTTP header field.

### Changed

- Open/Delivery Event Schemas

## [0.10.5](https://github.com/pusher/push-notifications-swift/compare/0.10.4...0.10.5) - 2018-03-20

### Added

- All asynchronous tasks are added into the serial queue in order to prevent race conditions.
- Execution of the tasks in the serial queue is suspended until we receive device id.

### Changed

- Minor improvements to the unit tests.

## [0.10.4](https://github.com/pusher/push-notifications-swift/compare/0.10.3...0.10.4) - 2018-03-13

### Changed

- Allow '-' (dash) character in the interest name as service now supports it.

## [0.10.3](https://github.com/pusher/push-notifications-swift/compare/0.10.2...0.10.3) - 2018-03-07

### Added

- Sync interests with Pusher Push Notifications service when app starts.

### Fixed

- Bug when `setSubscriptions` method would throw an exception.
