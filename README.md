# Busymate AI SDK for macOS — 1.1.2

## What it is for

This repository is for developers of **native Mac apps**. With it, your app shows your Busymate AI assistant's chat inside its own window. People ask in your app; the assistant answers from what you gave it about your business, and your team can take over the conversation. If your users sign in to your app, the chat can know who they are.

You need a Busymate AI workspace. [Try it with your website address](https://busymate.ai/try?utm_source=github&utm_medium=readme&utm_campaign=busymate-ai-sdk-macos), without signing up.

## What is in it

Official independent macOS Swift package for Busymate AI hosted chat in a native Mac app: a `WKWebView` on AppKit with a SwiftUI wrapper, the frozen identity bridge v2, the tap-triggered microphone adapter, unread follow-ups (badge and bubble) and openers (the assistant speaks first on a screen). Install once in your app; hosted chat receives web updates independently.

## Install with Swift Package Manager

In Xcode, File → Add Package Dependencies, use:

`https://github.com/serebano/busymate-ai-sdk-macos.git`

Choose **Exact Version 1.1.2** and add the `BusymateAI` product to your app target. Requires macOS 12+ and Swift tools 5.9+ (Swift 5 language mode). In a package manifest:

```swift
.package(url: "https://github.com/serebano/busymate-ai-sdk-macos.git", exact: "1.1.2")
// In your target's dependencies:
.product(name: "BusymateAI", package: "busymate-ai-sdk-macos")
```

## Integrate

`import BusymateAI`. The quickest path is `BusymateChatController`, which installs `BusymateBridge` (identity wire v2, immutable build 2.0.0) and `BusymateMicrophone` (wire 1, adapter 1.0.0) **before** the first load, pins top-level navigation to the exact allowed origins, sends other links to the default browser, forwards WebKit's media decision and recovers from web content process termination.

```swift
let chat = try BusymateChatController(
    chatURL: URL(string: "https://busymate.ai/chat/w/acme?channel=desktop_sdk&locale=en")!,
    bridge: .init(assistant: "acme", origins: ["https://busymate.ai"],
                  account: { Auth.shared.userId },                     // nil = signed out
                  mint: { request in try await Backend.mintBusymate(nonce: request.nonce, aud: request.aud) },
                  onClose: { window.close() }))
// AppKit:  window.contentViewController = BusymateChatViewController(chat: chat)
// SwiftUI: BusymateChatView(chat: chat)   // own `chat` in an ObservableObject, not in the view
```

The [AppKit example](Examples/ChatWindowController.swift) compiles against the package in CI. You can also install the two bridges on your own `WKWebView`; see [configuration](docs/configuration.md).

Your app target needs:

- `NSMicrophoneUsageDescription` in Info.plist ([sample](Examples/Info.plist)); localize it.
- With the App Sandbox: `com.apple.security.network.client` and `com.apple.security.device.audio-input` ([sample](Examples/App.entitlements)). With the hardened runtime outside the sandbox: the Audio Input capability (`com.apple.security.device.audio-input`).

1. Read [identity and authentication](docs/identity.md).
2. Configure the [complete SDK reference](docs/configuration.md).
3. Follow [microphone and voice integration](docs/microphone.md).
4. Add [unread follow-ups](docs/unread.md) and [openers](docs/openers.md) if you want the badge, the bubble and the assistant speaking first.
5. Validate on a real Mac using the acceptance checklist; no OS prompt should occur merely on opening chat.

When the user taps microphone or voice, chat asks the native adapter; macOS microphone (TCC) permission is requested then. Only an OS grant plus an allowed-origin WebKit media grant permits recording. Denial offers Retry; revoked permission is rechecked; cancelled chat cannot start capture after a late reply.

## Follow-ups and openers (1.1.0)

The chat page and your app talk over one channel, a `WKScriptMessageHandler` named `busymate` (the same shape as the iOS SDK). When the assistant follows up while the chat is closed, your app shows a launcher button with a count badge and a bubble with the first sentence; a click opens the chat at that message. Openers are the assistant speaking first on a screen of your app: bubbles, quick replies and a badge, chosen per screen in the Console. Openers are **on by default** (`openers: false` opts out); the workspace's Console Openers settings decide what shows.

```swift
Busymate.shared.configure(.init(assistant: "acme"))        // once, at app start
chat.attachBusymate()                                       // BusymateChatController, before its first load
Busymate.shared.onOpenChat = { showChatWindow(); chat.loadOpenerSeedIfAny() }
Busymate.shared.setScreen("Plans")                          // when a screen appears (opener per screen)
ContentView().busymateLauncher(title: "Acme")               // SwiftUI; AppKit: BusymateLauncherView
```

The visitor token is kept in the macOS Keychain and `POST /api/chat/unread` runs on configure, when the app becomes active and after the chat closes, so the badge is right even when the chat was never loaded in this run. No new permission, push or background task. Guides: [unread follow-ups](docs/unread.md) and [openers](docs/openers.md). Your own UI works too: `Busymate.shared.unread` (`AsyncStream`), `.unreadPublisher`, `.openers`, `.openerPublisher` and the delegate.

## Chat URL and channel

The default guest chat is `https://busymate.ai/chat/w/busyproxy?channel=desktop_sdk&locale=en` (`BusymateAI.guestChatURL()`). A Mac app pins **`desktop_sdk`**, the hosted product's channel for third-party desktop apps on the official desktop SDKs: the chat loads as the window's top-level page with no parent frame, uses the normal chat layout and applies `locale` on the first frame, and sessions are labelled "Desktop app (SDK)" in the Console. Do not use `desktop` — it is Busymate's own Console app and brings the Console's title-bar inset and styling — or `embed`, which requires an embed frame's parent page to be on the tenant's embed allow-list and is refused as a top-level web view. Your workspace owns hosted voice/history/knowledge/tools/handoff availability; native configuration does not fabricate backend capabilities or authenticate merely from an account ID. Integration guide: [busymate.ai/docs/guides/macos-sdk](https://busymate.ai/docs/guides/macos-sdk?utm_source=github&utm_medium=readme&utm_campaign=busymate-ai-sdk-macos).

## Run the example app

Open `example-app/BusymateSDKExample.xcodeproj`, select the `BusymateSDKExample` scheme and **My Mac**, and run. It consumes this SDK as a local Swift package and has a settings pane (chat URL, locale, origins, guest or identified mint callback, microphone on/off, callbacks) and an events log. See the [example guide](example-app/README.md). Build with `bash example-app/scripts/build.sh`; test with `bash example-app/scripts/test-config.sh`.

## Download the adapter

`BusymateMicrophone.swift` (microphone adapter 1.0.0, wire 1) ships in this SDK and is attached to every GitHub release, with `SHA256SUMS`:

- Latest release: https://github.com/serebano/busymate-ai-sdk-macos/releases/latest/download/BusymateMicrophone.swift
- Pinned, SDK 1.1.2: https://github.com/serebano/busymate-ai-sdk-macos/releases/download/1.1.2/BusymateMicrophone.swift
- Checksums: https://github.com/serebano/busymate-ai-sdk-macos/releases/download/1.1.2/SHA256SUMS (`shasum -a 256 -c SHA256SUMS --ignore-missing`)

The SDK installs the adapter itself; the standalone file is for audit and vendoring.

This repository and its releases are the only source of the adapter. busymate.ai no longer publishes adapter copies; its legacy `https://busymate.ai/sdk/microphone/1.0.0/` files stay frozen for existing integrations.

## Release process

Every release attaches each `adapterAssets` file from [release-manifest.json](release-manifest.json) under its basename, plus `SHA256SUMS` covering every asset. `python3 scripts/verify-release.py` checks that each adapter asset is pinned in `files` with a matching sha256.

## Versions and ownership

Platform distribution 1.1.2 is distinct from identity wire 2/build 2.0.0 and microphone wire 1/adapter 1.0.0. The macOS bridge is the AppKit port of the iOS file: the same envelope, operations, errors, events and origin rules, with `platform: "macos"` in `hello`. There is no legacy v1 identity bridge on macOS. The [release manifest](release-manifest.json) pins the source hashes. This repository is canonical for macOS SDK releases. Frozen web/shared contracts remain owned by the hosted product.

Run `bash scripts/check-macos.sh` on a Mac with Xcode. It verifies the manifest, builds the package, runs the SDK unit tests and typechecks the AppKit sample. It does not certify OS permission dialogs, App Store or notarized distribution, or your backend integration. See the [changelog](CHANGELOG.md) and the [v2 wire contract](CONTRACT-v2.md).

## Part of Busymate AI

[Busymate AI](https://busymate.ai?utm_source=github&utm_medium=readme&utm_campaign=busymate-ai-sdk-macos) gives a business its own AI assistant. It answers customers on the website, in messaging apps, by email and inside the business's own apps, and hands over to a person when one is needed. The product itself is closed source; these are its public repositories:

- **Start here:** [busymate-ai](https://github.com/serebano/busymate-ai), with what the product is, issues and discussions
- **SDKs:** [Web](https://github.com/serebano/busymate-ai-sdk-web) · [iOS](https://github.com/serebano/busymate-ai-sdk-ios) · [Android](https://github.com/serebano/busymate-ai-sdk-android) · **macOS** (this one) · [Windows](https://github.com/serebano/busymate-ai-sdk-windows) · [Linux](https://github.com/serebano/busymate-ai-sdk-linux) · [Electron](https://github.com/serebano/busymate-ai-sdk-electron) · [Tauri](https://github.com/serebano/busymate-ai-sdk-tauri) · [Verify](https://github.com/serebano/busymate-ai-sdk-verify)
- **Plugins for AI apps:** [Claude](https://github.com/serebano/busymate-ai-plugin-anthropic) · [ChatGPT and Codex](https://github.com/serebano/busymate-ai-plugin-openai)
- **Integrations and apps:** [Shopify app](https://github.com/serebano/busymate-ai-connector-shopify) · [Desktop app downloads](https://github.com/serebano/busymate-ai-desktop)

[Documentation](https://busymate.ai/docs?utm_source=github&utm_medium=readme&utm_campaign=busymate-ai-sdk-macos) · [SDK overview](https://busymate.ai/docs/guides/sdks?utm_source=github&utm_medium=readme&utm_campaign=busymate-ai-sdk-macos) · [Report a problem](https://github.com/serebano/busymate-ai/issues/new/choose)

## License

[MIT](LICENSE)
