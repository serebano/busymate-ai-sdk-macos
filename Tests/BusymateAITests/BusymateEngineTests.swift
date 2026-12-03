import Combine
import WebKit
import XCTest
@testable import BusymateAI

/// A stub transport: answers by path, records every request.
private final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?
    nonisolated(unsafe) static var requests: [URLRequest] = []
    /// Each test's session stamps its requests with this id; a late request of an earlier test is ignored.
    nonisolated(unsafe) static var runID = ""
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let mine = request.value(forHTTPHeaderField: "X-Test-Run") == Self.runID
        if mine { Self.requests.append(request) }
        let (status, body) = (mine ? Self.handler?(request) : nil) ?? (204, Data())
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private final class MemoryStore: BusymateTokenStoring {
    var tokens: [String: String] = [:]
    func token(for assistant: String) -> String? { tokens[assistant] }
    func save(_ token: String, for assistant: String) -> Bool { tokens[assistant] = token; return true }
    func delete(for assistant: String) -> Bool { tokens[assistant] = nil; return true }
}

/// The macOS engine end to end on the host: follow-up channel, unread request, opener fetch, caps, seeding.
@MainActor
final class BusymateEngineTests: XCTestCase {
    private let token = "v1.eyJ0IjoiYWNtZSJ9.c2lnbmF0dXJlLXNpZ25hdHVyZQ"
    private var store: MemoryStore!
    private var busymate: Busymate!
    private var defaults: UserDefaults!

    override func setUp() {
        StubProtocol.runID = UUID().uuidString
        StubProtocol.requests = []
        StubProtocol.handler = nil
        store = MemoryStore()
        defaults = UserDefaults(suiteName: "ai.busymate.tests." + UUID().uuidString)!
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        config.httpAdditionalHeaders = ["X-Test-Run": StubProtocol.runID]
        busymate = Busymate(store: store, defaults: defaults, session: URLSession(configuration: config))
    }

    private func wait(_ what: String, timeout: TimeInterval = 3, until: () -> Bool) async {
        let end = Date().addingTimeInterval(timeout)
        while !until(), Date() < end { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(until(), what)
    }

    private let openerJSON = #"{"id":"op_1","render":"r9","messages":["Hi there","Need a hand?"],"replies":["Pricing","Talk to a human"],"trigger":{"kind":"delay","value":0}}"#

    func testOpenersAreOnByDefaultAndFalseOptsOut() {
        XCTAssertTrue(Busymate.Configuration(assistant: "acme").openers)
        XCTAssertFalse(Busymate.Configuration(assistant: "acme", openers: false).openers)
    }

    func testHandlerNameIsBusymate() { XCTAssertEqual(Busymate.handlerName, "busymate") }

    func testAttachRegistersTheHandlerOnceAndDetachRemovesIt() {
        let web = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        busymate.attach(to: web)
        busymate.attach(to: web) // a second attach replaces the handler; WebKit would throw on a duplicate name
        busymate.detach(from: web)
    }

    func testConfigureAsksTheServerWithTheStoredTokenAndPublishesTheBadge() async {
        store.tokens["acme"] = token
        StubProtocol.handler = { request in
            request.url!.path == "/api/chat/unread"
                ? (200, Data(#"{"n":2,"t":"Still thinking about it?","at":"2026-12-02T09:30:00Z"}"#.utf8)) : (204, Data())
        }
        busymate.configure(.init(assistant: "acme", openers: false))
        await wait("badge") { self.busymate.currentUnread.count == 2 }
        XCTAssertEqual(busymate.teaser?.preview, "Still thinking about it?")
        XCTAssertEqual(busymate.badgeCount, 2)
        let request = StubProtocol.requests.first { $0.url!.path == "/api/chat/unread" }
        XCTAssertEqual(request?.value(forHTTPHeaderField: "X-Busymate-SDK"), "macos/" + BusymateAI.sdkVersion)
        busymate.dismissTeaser()
        XCTAssertNil(busymate.teaser)
        XCTAssertEqual(busymate.currentUnread.count, 2, "closing the bubble keeps the badge")
        busymate.reset()
        XCTAssertNil(store.token(for: "acme"))
        XCTAssertEqual(busymate.currentUnread.count, 0)
    }

    func testNoUnreadRequestWithoutAToken() async {
        busymate.configure(.init(assistant: "acme", openers: false))
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(StubProtocol.requests.isEmpty)
    }

    func testOpenerIsFetchedForTheScreenShownAndSeedsTheNextChatURL() async {
        StubProtocol.handler = { [openerJSON] request in
            request.url!.path == "/api/openers/v1" ? (200, Data(openerJSON.utf8)) : (204, Data())
        }
        busymate.configure(.init(assistant: "acme"))
        busymate.setScreen("Plans")
        await wait("opener shown") { self.busymate.opener != nil }
        XCTAssertEqual(busymate.opener?.messages, ["Hi there", "Need a hand?"])
        XCTAssertEqual(busymate.openerBadge, 2)
        let get = StubProtocol.requests.first { $0.url!.path == "/api/openers/v1" && $0.httpMethod == "GET" }!
        let items = Dictionary(uniqueKeysWithValues: URLComponents(url: get.url!, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(items["s"], "macos")
        XCTAssertEqual(items["p"], "screen:Plans")
        await wait("shown event") { StubProtocol.requests.contains { $0.url!.path == "/api/openers/v1/event" } }
        busymate.tapOpenerReply(1)
        XCTAssertNil(busymate.opener)
        XCTAssertEqual(busymate.openerBadge, 0)
        let base = URL(string: "https://busymate.ai/chat/w/acme?channel=desktop_sdk")!
        let seeded = busymate.seededChatURL(base)?.absoluteString ?? ""
        XCTAssertTrue(seeded.contains("opener=op_1.r9") && seeded.contains("reply=1"), seeded)
        XCTAssertNil(busymate.seededChatURL(base), "the seed is used once")
    }

    func testTheFirstScreenOfAFirstLaunchStillGetsItsOpenerWhenTheTokenArrivesAfterIt() async {
        // The server only has an opener for a visitor it knows (the request carries the token).
        StubProtocol.handler = { [openerJSON] request in
            guard request.url!.path == "/api/openers/v1" else { return (204, Data()) }
            return request.url!.query?.contains("v=") == true ? (200, Data(openerJSON.utf8)) : (204, Data())
        }
        busymate.configure(.init(assistant: "acme"))
        busymate.setScreen("Plans") // before the chat has said who the visitor is
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertNil(busymate.opener)
        busymate.acceptVisitorIdentity(token) // the first launch: the token follows the screen
        await wait("opener shown after the token") { self.busymate.opener != nil }
        XCTAssertEqual(busymate.opener?.screen, "Plans")
    }

    func testOptingOutMakesNoOpenerRequest() async {
        busymate.configure(.init(assistant: "acme", openers: false))
        busymate.setScreen("Plans")
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(StubProtocol.requests.isEmpty)
        XCTAssertNil(busymate.opener)
    }

    func testAWaitingFollowUpWinsOverTheOpener() async {
        store.tokens["acme"] = token
        StubProtocol.handler = { [openerJSON] request in
            switch request.url!.path {
            case "/api/chat/unread": return (200, Data(#"{"n":1,"t":"Follow-up","at":null}"#.utf8))
            case "/api/openers/v1": return (200, Data(openerJSON.utf8))
            default: return (204, Data())
            }
        }
        busymate.configure(.init(assistant: "acme"))
        await wait("unread") { self.busymate.currentUnread.count == 1 }
        busymate.setScreen("Plans")
        try? await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertNil(busymate.opener, "the follow-up is waiting; the opener holds back")
    }

    func testNoOpenerAnswerMeansNothingShows() async {
        StubProtocol.handler = { _ in (204, Data()) }
        busymate.configure(.init(assistant: "acme"))
        busymate.setScreen("Home")
        await wait("asked") { !StubProtocol.requests.isEmpty }
        XCTAssertNil(busymate.opener)
    }

    func testNAboveTheDesktopLimitIsDropped() {
        XCTAssertNil(BusymateChatMessage.parse(["type": "support.chat.v1.unread", "n": 10_000] as [String: Any]))
        XCTAssertNotNil(BusymateChatMessage.parse(["type": "support.chat.v1.unread", "n": 9999] as [String: Any]))
    }
}
