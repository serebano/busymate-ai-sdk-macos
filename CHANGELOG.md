# Changelog

## Unreleased

- License: the SDK is now MIT. Adds a `LICENSE` file; packages carry it from the next release. No SDK code or wire change.

## 1.1.2

- **Bubbles read on any window background** (serebano/busymate-ai-src#7676). The follow-up bubble, the opener bubbles and the quick replies wear one elevation: a hairline edge, a tight contact shadow and a soft ambient one (the website widget's values: 1 pt edge, `0 1 2` and `0 6 20` at 13% black). The quick replies had no shadow, and the opener's scroll view cut the bubbles' shadow 4 pt from their edge (macOS 14+: `scrollClipDisabled`). In dark mode the edge turns light and the shadows deepen. `BusymateOpenerUI.swift` and `BusymateUnreadUI.swift` only; no layout change, no asset, no request, no API or wire change.

## 1.1.1

Opener fix (serebano/busymate-ai-src#7676). On a first launch the chat sends the visitor token after the host set the first screen; accepting the new token dropped the opener request and nothing asked again, so that first screen never got its opener. A new visitor token now asks again for the current screen. `BusymateAI.swift` carries the new version; the identity bridge, microphone adapter and `BusymateChat.swift` are unchanged.

## 1.1.0

Follow-ups (unread badge and bubble) and openers on the Mac, the AppKit/macOS port of the iOS 1.0.6 + 1.1.0 engine (serebano/busymate-ai-src#7676; contract `followups-every-surface-contract.md`). New `Busymate.swift`, `BusymateUnread.swift`, `BusymateUnreadUI.swift`, `BusymateOpener.swift`, `BusymateOpenerUI.swift`, `BusymateLaunch.swift`; `BusymateAI.swift` carries the new version. Identity bridge v2 (build 2.0.0), the microphone adapter and `BusymateChat.swift` are byte-identical to 1.0.4.

- **Channel.** `Busymate.shared.attach(to: webView)` (or `BusymateChatController.attachBusymate()`) registers the `WKScriptMessageHandler` `busymate`, exactly the iOS shape, so the chat page needs no change. The page posts `support.chat.v1.unread {n, t, at}` and `support.chat.v1.identity {v}`; the app sends `support.chat.v1.open` (`window.postMessage` in the page world). Only Busymate's chat origins for your assistant (plus exact https origins you list) are heard; messages are schema-checked (at most 4 KB, `n` 0 to 9999, `t` cut to 80, token `^[A-Za-z0-9._~+/=:-]{16,2048}$`) and unknown types are dropped.
- **Works with the chat closed.** The visitor token lives in the macOS Keychain (generic password `ai.busymate.sdk.visitor`, never logged). `Busymate.refreshUnread()` asks `POST /api/chat/unread` (header `X-Busymate-SDK: macos/<version>`); it runs on `configure`, whenever the app becomes active, after the Mac wakes and after `chatDidClose()`.
- **API.** `Busymate.shared.unread` (`AsyncStream`), `.unreadPublisher` (Combine), `BusymateDelegate`, `BusymateUnread { count, preview, at }`, `openChat()`, `dismissTeaser()`, `reset()`.
- **Openers (on by default; `Configuration(openers: false)` opts out).** `setScreen(_:)`, `opener`, `openerBadge`, `badgeCount`, `openers` / `openerPublisher` / `busymateDidUpdateOpener(_:)`, `tapOpenerReply(_:)`, `dismissOpener()`, `chatURL(_:)` / `seededChatURL(_:)`, `BusymateChatController.loadOpenerSeedIfAny()`. `GET /api/openers/v1` (`s=macos`) per screen and language with the stored token, answer checked, cached per screen for the launch; `delay` triggers honoured, caps on the device (one per launch, three per 7 days, 7 quiet days after dismiss), a waiting follow-up wins, events `shown`, `tapped`, `replied`, `dismissed`, `held`, control groups and testing mode as on iOS; the next chat address carries `opener=<id>.<render>` (and `reply=<index>`).
- **Built-in UI** (SwiftUI + AppKit; accent colour, light/dark, Reduce Motion, VoiceOver): `BusymateLauncherButton` with a count badge, `BusymateTeaserBubble`, `BusymateOpenerBubbles`, `BusymateLauncher` / `.busymateLauncher()`, `BusymateLauncherButtonView`, `BusymateTeaserBubbleView`, `BusymateOpenerBubblesView`, `BusymateLauncherView`. Visual polish still needs a design pass.
- Example app: a **Home** tab with the launcher and a screen picker, openers settings, the Chat tab title carries the unread count. Guides: `docs/unread.md`, `docs/openers.md`. Tests: 56 new host-side tests (channel validation, origins, token store, requests, caps, seeding, events, and the engine against a stubbed transport). Version 1.0.4 stays immutable. The release waits for the physical Mac proof.

## 1.0.4

The default hosted chat address is now `https://busymate.ai/chat/w/<assistant>` (default guest chat `https://busymate.ai/chat/w/busyproxy?channel=desktop_sdk&locale=en`), the single chat path across busymate.ai. Existing `/support/<assistant>` addresses keep working: Busymate redirects them permanently and the SDK only checks the origin, so a stored URL needs no migration. The identity wire v2 (build 2.0.0) and the microphone adapter 1.0.0 are unchanged (serebano/busymate-ai-src#6080). Distribution 1.0.3 is skipped on this platform so every Busymate SDK shares one 1.0.4 release.

## 1.0.2

Release packaging: the microphone adapter source (`BusymateMicrophone.swift` sha256 `419630cec81f2bb9ead8ffc0d0db1e4e1aa640a9b35cbc7e622a3325b2b7fdc4`; adapter 1.0.0, wire 1) is attached to every GitHub release and listed in `SHA256SUMS`; docs link the release ([Download the adapter](docs/microphone.md#download-the-adapter)). `release-manifest.json` lists `adapterAssets` and `scripts/verify-release.py` checks them. No adapter or bridge code change (refs serebano/busymate-ai-src#2156).

## 1.0.1

The default guest chat and `BusymateAI.channel` move from `channel=desktop` to `channel=desktop_sdk`, the hosted channel for third-party desktop apps (serebano/busymate-ai-src#1849). The chat now loads with the normal layout (no Console title-bar inset) and applies `locale` on the first frame. `desktop` is reserved for Busymate's own Console app. Identity bridge v2 (build 2.0.0) and microphone adapter 1.0.0 are unchanged. Replace any hard-coded `channel=desktop` in your own chat URL with `channel=desktop_sdk`.

## 1.0.0

First macOS distribution: identity bridge v2 (wire 2, build 2.0.0) ported to AppKit with the iOS wire unchanged and `platform: "macos"`; microphone adapter 1.0.0 using the macOS microphone TCC permission (`AVCaptureDevice`); `BusymateChatController` / `BusymateChatViewController` / `BusymateChatView` hosts with origin-pinned navigation, external links, media forwarding and web content process recovery. Default guest chat uses `channel=desktop`. Includes unit tests for bridge message handling, origin checks, microphone semantics and navigation policy, plus a sandboxed SwiftUI example app with a settings pane.
