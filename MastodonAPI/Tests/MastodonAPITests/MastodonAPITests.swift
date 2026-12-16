import Combine
import Foundation
import Mastodon
@testable import MastodonAPI
import MastodonAPIStubs
import XCTest

final class MastodonAPITests: XCTestCase {
    func testPublicTimelinePreservesStringCursor() {
        let cursor = "01FBYKMD1KBMJ0W6JF1YZ3VY5D"
        let endpoint = Paged(StatusesEndpoint.timelinesPublic(local: true), maxId: cursor, limit: 1)

        XCTAssertEqual(endpoint.pathComponents, ["api", "v1", "timelines", "public"])
        XCTAssertEqual(endpoint.queryParameters, [
            URLQueryItem(name: "local", value: "true"),
            URLQueryItem(name: "max_id", value: cursor),
            URLQueryItem(name: "limit", value: "1")
        ])
    }

    func testTimelineDecodesAllStatusesWhenOnePollHasHiddenCounts() throws {
        var timeline = try XCTUnwrap(JSONSerialization.jsonObject(with: StubData.timeline) as? [[String: Any]])
        XCTAssertGreaterThan(timeline.count, 1)

        timeline[0]["poll"] = [
            "id": "01FBYKMD1KBMJ0W6JF1YZ3VY5D",
            "expires_at": NSNull(),
            "expired": false,
            "multiple": false,
            "votes_count": 0,
            "voters_count": NSNull(),
            "options": [
                ["title": "FreeBSD", "votes_count": NSNull()],
                ["title": "macOS", "votes_count": NSNull()]
            ],
            "emojis": []
        ]
        let data = try JSONSerialization.data(withJSONObject: timeline)
        let statuses = try MastodonDecoder().decode([Status].self, from: data)
        let poll = try XCTUnwrap(statuses.first?.poll)

        XCTAssertEqual(statuses.count, timeline.count)
        XCTAssertNil(poll.participationCount)
    }

    func testTrendingTagsUsesModernEndpointWhenAvailable() throws {
        let tags = try requestStubbedTrendingTags(host: "modern.example.invalid")

        XCTAssertEqual(tags.map(\.name), ["modern"])
        XCTAssertTrue(tags.first?.history?.isEmpty == true)
    }

    func testTimelineRetainsStatusesAndValidEmojisWhenAnEmojiHasNoUsableURL() throws {
        let timeline = try timelineWithMixedEmojis()
        let decoder = MastodonDecoder()
        let statuses = try decoder.decode([Status].self, from: JSONSerialization.data(withJSONObject: timeline))

        XCTAssertEqual(statuses.map(\.id), timeline.compactMap { $0["id"] as? String })
        let status = try XCTUnwrap(statuses.first)
        try assertMixedEmojisPreserved(in: status)

        let encoded = try emojiRoundTripEncoder().encode(statuses)
        let roundTrip = try decoder.decode([Status].self, from: encoded)
        XCTAssertEqual(roundTrip.map(\.id), statuses.map(\.id))
        try assertMixedEmojisPreserved(in: XCTUnwrap(roundTrip.first))
    }

    func testNotificationsRetainAccountsAndNestedStatusesWhenEmojisAreInvalid() throws {
        let timeline = try timelineWithMixedEmojis()
        var account = try XCTUnwrap(JSONSerialization.jsonObject(with: StubData.account) as? [String: Any])
        account["emojis"] = mixedEmojis
        let payload: [[String: Any]] = [
            [
                "id": "mention-notification",
                "type": "mention",
                "created_at": "2020-09-01T12:00:00.000Z",
                "account": account,
                "status": try XCTUnwrap(timeline.first)
            ],
            [
                "id": "follow-notification",
                "type": "follow",
                "created_at": "2020-09-01T12:01:00.000Z",
                "account": account
            ]
        ]
        let decoder = MastodonDecoder()
        let data = try JSONSerialization.data(withJSONObject: payload)
        let notifications = try decoder.decode([MastodonNotification].self, from: data)
        let encoded = try emojiRoundTripEncoder().encode(notifications)
        let roundTrip = try decoder.decode([MastodonNotification].self, from: encoded)

        for page in [notifications, roundTrip] {
            XCTAssertEqual(page.map(\.id), ["mention-notification", "follow-notification"])
            let mention = try XCTUnwrap(page.first)
            XCTAssertEqual(mention.type, .mention)
            assertMixedEmojisPreserved(mention.account.emojis)
            let status = try XCTUnwrap(mention.status)
            XCTAssertEqual(status.id, timeline.first?["id"] as? String)
            try assertMixedEmojisPreserved(in: status)
            let follow = try XCTUnwrap(page.last)
            XCTAssertEqual(follow.type, .follow)
            XCTAssertNil(follow.status)
        }
    }

    func testCustomEmojisEndpointRetainsUsablePickerEmojisInOrder() throws {
        let data = try JSONSerialization.data(withJSONObject: mixedEmojis)
        let emojis = try MastodonDecoder().decode(EmojisEndpoint.ResultType.self, from: data)

        assertMixedEmojisPreserved(emojis.wrappedValue)
        XCTAssertTrue(emojis.wrappedValue.allSatisfy(\.visibleInPicker))
    }

    func testCustomEmojiDecodingSkipsMalformedRowsAndRecoversValidImageFields() throws {
        let unicodeURL = "https://example.invalid/表情/風.gif?signature=a%2Fb"
        let rows: [Any] = [
            NSNull(), 123, [],
            ["shortcode": "bad", "url": false, "static_url": "/relative.png"],
            ["shortcode": "broken:token", "url": unicodeURL],
            ["shortcode": "海風", "url": unicodeURL, "static_url": 12, "category": false],
            ["shortcode": "still-ok", "url": "https://", "static_url": unicodeURL, "visible_in_picker": true]
        ]
        let decoded = try MastodonDecoder().decode(
            Emoji.ImageCollection.self, from: JSONSerialization.data(withJSONObject: rows)).wrappedValue

        XCTAssertEqual(decoded.map(\.shortcode), ["海風", "still-ok"])
        XCTAssertEqual(decoded.map(\.visibleInPicker), [false, true])
        XCTAssertTrue(decoded.allSatisfy { $0.url.raw == unicodeURL && $0.staticUrl == $0.url })
    }

    func testGoToSocialAvatarSourcesPreservePreferredOrderAndTolerateMissingURLs() throws {
        var payload = try XCTUnwrap(JSONSerialization.jsonObject(with: StubData.account) as? [String: Any])
        let animated = try XCTUnwrap(URL(string: "https://media.example.invalid/fileserver/avatar/original.webp"))
        let still = try XCTUnwrap(URL(string: "https://media.example.invalid/fileserver/avatar/static.png"))
        let decoder = MastodonDecoder()

        func decodeAccount() throws -> Account {
            try decoder.decode(Account.self, from: JSONSerialization.data(withJSONObject: payload))
        }

        payload["avatar"] = animated.absoluteString
        payload["avatar_static"] = still.absoluteString
        let both = try decodeAccount()
        XCTAssertEqual(both.avatarRequest(animates: true).urls, [animated, still])
        XCTAssertEqual(both.avatarRequest(animates: false).urls, [still, animated])

        payload["avatar_static"] = nil
        let onlyAnimated = try decodeAccount()
        XCTAssertEqual(onlyAnimated.avatarRequest(animates: false).urls, [animated])
        XCTAssertFalse(onlyAnimated.avatarRequest(animates: false).animates)

        payload["avatar"] = NSNull()
        payload["avatar_static"] = still.absoluteString
        XCTAssertEqual(try decodeAccount().avatarRequest(animates: true).urls, [still])

        payload["avatar"] = still.absoluteString
        XCTAssertEqual(try decodeAccount().avatarRequest(animates: true).urls, [still])

        payload["avatar"] = 451
        payload["avatar_static"] = "/relative/avatar.png"
        let invalid = try decodeAccount()
        XCTAssertEqual(invalid.id, both.id)
        XCTAssertTrue(invalid.avatarRequest(animates: true).urls.isEmpty)
        XCTAssertTrue(invalid.avatarRequest(animates: false).urls.isEmpty)

        payload["avatar"] = "https://"
        payload["avatar_static"] = "file:///tmp/avatar.png"
        XCTAssertTrue(try decodeAccount().avatarRequest(animates: true).urls.isEmpty)
    }

    func testOwnPostUsesLateLocalCatalogButRemoteBoostDoesNotBorrowIt() throws {
        var local = try localEmojiStatusPayload()
        let author = try XCTUnwrap(local["account"] as? [String: Any])
        let accountID = try XCTUnwrap(author["id"] as? String)

        let asset = "https://example.invalid/emojis/fallback.png"
        let rows = ["wave-hi", "海風", "code", "link", "remote@other.example", "warning"]
            .map { emoji($0, animated: nil, staticImage: asset) }
        let catalog = try MastodonDecoder().decode(
            Emoji.ImageCollection.self, from: JSONSerialization.data(withJSONObject: rows)).wrappedValue
        let localCatalog = Emoji.index(catalog)

        let decoder = MastodonDecoder()
        func decode(_ payload: [String: Any]) throws -> Status {
            try decoder.decode(Status.self, from: JSONSerialization.data(withJSONObject: payload))
        }

        let status = try decode(local)
        XCTAssertTrue(status.emojis.isEmpty)
        XCTAssertTrue(Emoji.forStatus(status, ownAccountID: accountID, localCatalog: [:]).isEmpty)
        let resolved = Emoji.forStatus(status, ownAccountID: accountID, localCatalog: localCatalog)
        XCTAssertEqual(resolved.map(\.shortcode), ["wave-hi", "海風", "warning"])
        let matched = Emoji.matches(in: status.content.attributed, emojis: catalog)
        let displayed = status.content.attributed.string as NSString
        XCTAssertEqual(matched.map { displayed.substring(with: $0.range) }, [
            ":wave-hi:", ":海風:", ":wave-hi:", ":remote@other.example:"
        ])

        var remote = local
        var remoteAuthor = author
        remoteAuthor["id"] = "remote-author"
        remoteAuthor["acct"] = "author@other.example"
        remote["account"] = remoteAuthor
        remote["id"] = "remote-post"
        remote["emojis"] = NSNull()

        var ownBoost = local
        ownBoost["reblog"] = remote
        XCTAssertTrue(
            Emoji.forStatus(try decode(ownBoost), ownAccountID: accountID, localCatalog: localCatalog).isEmpty)

        var remoteBoost = remote
        remoteBoost["reblog"] = local
        XCTAssertEqual(Emoji.forStatus(try decode(remoteBoost), ownAccountID: accountID, localCatalog: localCatalog),
                       resolved)

        let specificURL = "https://other.example/status-specific.gif"
        local["emojis"] = [emoji("wave-hi", animated: specificURL, staticImage: nil)]
        let preferred = Emoji.forStatus(try decode(local), ownAccountID: accountID, localCatalog: localCatalog)
        XCTAssertEqual(preferred.map(\.shortcode), resolved.map(\.shortcode))
        XCTAssertEqual(preferred.first?.url.raw, specificURL)
    }

    func testTrendingTagsFallsBackWhenModernEndpointReturnsNotFound() throws {
        let tags = try requestStubbedTrendingTags(host: "legacy.example.invalid")

        XCTAssertEqual(tags.map(\.name), ["legacy"])
    }

    func testTrendingTagsDoesNotFallBackOnServerError() {
        XCTAssertThrowsError(try requestStubbedTrendingTags(host: "error.example.invalid")) { error in
            XCTAssertEqual((error as? APIError)?.error, "Trends unavailable")
        }
    }

    /// Run against a disposable instance with two visible local public posts, one with
    /// hidden poll results from another account and one mentioning the token's owner.
    func testLocalGoToSocial() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let token = environment["METATEXT_GTS_TEST_TOKEN"], !token.isEmpty else {
            throw XCTSkip("Set METATEXT_GTS_TEST_TOKEN to enable the local GoToSocial test.")
        }

        let pollStatusID = try XCTUnwrap(environment["METATEXT_GTS_TEST_POLL_STATUS_ID"])
        let url = try loopbackURL(environment["METATEXT_GTS_TEST_URL"] ?? "http://127.0.0.1:18765")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 10
        configuration.connectionProxyDictionary = [:]
        let session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        let client = MastodonAPIClient(session: session, instanceURL: url)
        let instance = try response(client.request(InstanceEndpoint.instance))
        XCTAssertFalse(instance.version.isEmpty)
        _ = try response(client.requestTrendingTags())

        client.accessToken = token
        let account = try response(client.request(AccountEndpoint.verifyCredentials))
        XCTAssertFalse(account.id.isEmpty)
        let preferences = try response(client.request(PreferencesEndpoint.preferences))
        XCTAssertEqual(preferences.readingExpandMedia, .default)
        _ = try response(client.pagedRequest(StatusesEndpoint.timelinesHome, limit: 1))

        let timeline = StatusesEndpoint.timelinesPublic(local: true)
        let first = try response(client.pagedRequest(timeline, limit: 1))
        let firstStatus = try XCTUnwrap(first.result.first)
        let maxID = try XCTUnwrap(first.info.maxId)
        let second = try response(client.pagedRequest(timeline, maxId: maxID, limit: 1))
        let secondStatus = try XCTUnwrap(second.result.first)
        XCTAssertNotEqual(firstStatus.id, secondStatus.id)

        let pollStatus = try response(client.request(StatusEndpoint.status(id: pollStatusID)))
        let poll = try XCTUnwrap(pollStatus.poll)
        XCTAssertNotEqual(pollStatus.account.id, account.id)
        XCTAssertFalse(poll.options.isEmpty)
        XCTAssertTrue(poll.options.allSatisfy { $0.votesCount == nil })
        XCTAssertNil(poll.participationCount)
        let refreshedPoll = try response(client.request(PollEndpoint.poll(id: poll.id)))
        XCTAssertEqual(refreshedPoll.options, poll.options)

        let notifications = try response(client.pagedRequest(NotificationsEndpoint.notifications(excludeTypes: [])))
        let mention = try XCTUnwrap(notifications.result.first { $0.type == .mention })
        let detail = try response(client.request(NotificationEndpoint.notification(id: mention.id)))
        XCTAssertEqual(detail.id, mention.id)
        let mentionedStatus = try XCTUnwrap(detail.status)
        XCTAssertTrue(mentionedStatus.mentions.contains { $0.id == account.id })
        let context = try response(client.request(ContextEndpoint.context(id: mentionedStatus.id)))
        XCTAssertFalse((context.ancestors + context.descendants).contains { $0.id == mentionedStatus.id })

        let search = ResultsEndpoint.search(.init(query: pollStatus.account.acct, type: .accounts, resolve: false))
        let results = try response(client.request(search))
        XCTAssertTrue(results.accounts.contains { $0.id == pollStatus.account.id })

        try exerciseInteractions(client, status: pollStatus)
        try exercisePosting(client, accountID: account.id)
    }
}

private extension MastodonAPITests {
    private func localEmojiStatusPayload() throws -> [String: Any] {
        let timeline = try XCTUnwrap(JSONSerialization.jsonObject(with: StubData.timeline) as? [[String: Any]])
        var local = try XCTUnwrap(timeline.first)
        local["id"] = "own-gts-post"
        local["emojis"] = nil
        local["reblog"] = NSNull()
        local["content"] = """
            <p>中文：:wave-hi::海風:，👩🏽‍💻 :wave-hi:！<code>:code:</code>
            <a href="https://example.invalid/:link:">:link:</a> :remote@other.example: :unknown:</p>
            """
        local["spoiler_text"] = ":warning:"
        return local
    }

    private func timelineWithMixedEmojis() throws -> [[String: Any]] {
        var timeline = try XCTUnwrap(JSONSerialization.jsonObject(with: StubData.timeline) as? [[String: Any]])
        let first = try XCTUnwrap(timeline.first)
        XCTAssertGreaterThan(timeline.count, 1)

        var account = try XCTUnwrap(first["account"] as? [String: Any])
        account["emojis"] = mixedEmojis
        var reblog = first
        reblog["id"] = "reblogged-status"
        reblog["account"] = account
        reblog["reblog"] = NSNull()

        timeline[0]["account"] = account
        timeline[0]["emojis"] = mixedEmojis
        timeline[0]["content"] = "<p>An unavailable emoji :blank: still has text.</p>"
        timeline[0]["reblog"] = reblog
        return timeline
    }

    private var mixedEmojis: [[String: Any]] {
        let base = "https://example.invalid/emojis/"
        return [
            emoji("first", animated: base + "first.gif", staticImage: base + "first.png"),
            emoji("blank", animated: "", staticImage: ""),
            emoji("only_animated", animated: base + "only-animated.gif", staticImage: NSNull()),
            emoji("missing", animated: nil, staticImage: nil),
            emoji("null", animated: NSNull(), staticImage: NSNull()),
            emoji("relative", animated: "/relative.gif", staticImage: "//example.invalid/relative.png"),
            emoji("only_static", animated: nil, staticImage: base + "only-static.png"),
            emoji("last", animated: base + "last.gif", staticImage: base + "last.png")
        ]
    }

    private func emoji(_ shortcode: String, animated: Any?, staticImage: Any?) -> [String: Any] {
        var emoji: [String: Any] = ["shortcode": shortcode, "visible_in_picker": true]
        emoji["url"] = animated
        emoji["static_url"] = staticImage
        return emoji
    }

    private func assertMixedEmojisPreserved(in status: Status) throws {
        XCTAssertEqual(status.content.raw, "<p>An unavailable emoji :blank: still has text.</p>")
        XCTAssertTrue(status.content.attributed.string.contains(":blank:"))
        assertMixedEmojisPreserved(status.emojis)
        assertMixedEmojisPreserved(status.account.emojis)
        let reblog = try XCTUnwrap(status.reblog)
        XCTAssertEqual(reblog.id, "reblogged-status")
        assertMixedEmojisPreserved(reblog.account.emojis)
    }

    private func assertMixedEmojisPreserved(_ emojis: [Emoji], file: StaticString = #filePath, line: UInt = #line) {
        let base = "https://example.invalid/emojis/"
        XCTAssertEqual(emojis.map(\.shortcode), ["first", "only_animated", "only_static", "last"],
                       file: file, line: line)
        XCTAssertEqual(emojis.map(\.url.raw), [
            base + "first.gif", base + "only-animated.gif", base + "only-static.png", base + "last.gif"
        ], file: file, line: line)
        XCTAssertEqual(emojis.map(\.staticUrl.raw), [
            base + "first.png", base + "only-animated.gif", base + "only-static.png", base + "last.png"
        ], file: file, line: line)
    }

    private func emojiRoundTripEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private func requestStubbedTrendingTags(host: String) throws -> [Tag] {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [TrendingTagsStub.self]
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        let url = try XCTUnwrap(URL(string: "https://\(host)"))
        let client = MastodonAPIClient(session: session, instanceURL: url)
        return try response(client.requestTrendingTags())
    }

    private func exerciseInteractions(_ client: MastodonAPIClient, status: Status) throws {
        XCTAssertFalse(status.favourited)
        XCTAssertFalse(status.bookmarked)
        guard !status.favourited, !status.bookmarked else { return }

        var restoreFavourite = true
        defer {
            if restoreFavourite {
                XCTAssertNoThrow(try response(client.request(StatusEndpoint.unfavourite(id: status.id))))
            }
        }
        let favourite = try response(client.request(StatusEndpoint.favourite(id: status.id)))
        XCTAssertTrue(favourite.favourited)
        let unfavourite = try response(client.request(StatusEndpoint.unfavourite(id: status.id)))
        XCTAssertFalse(unfavourite.favourited)
        restoreFavourite = unfavourite.favourited

        var restoreBookmark = true
        defer {
            if restoreBookmark {
                XCTAssertNoThrow(try response(client.request(StatusEndpoint.unbookmark(id: status.id))))
            }
        }
        let bookmark = try response(client.request(StatusEndpoint.bookmark(id: status.id)))
        XCTAssertTrue(bookmark.bookmarked)
        let unbookmark = try response(client.request(StatusEndpoint.unbookmark(id: status.id)))
        XCTAssertFalse(unbookmark.bookmarked)
        restoreBookmark = unbookmark.bookmarked
    }

    private func exercisePosting(_ client: MastodonAPIClient, accountID: String) throws {
        let text = "Metatext local test \(UUID().uuidString)"
        let posted = try response(client.request(StatusEndpoint.post(.init(
            inReplyToId: nil,
            text: text,
            spoilerText: "",
            mediaIds: [],
            visibility: .unlisted,
            sensitive: false,
            pollOptions: [],
            pollExpiresIn: 0,
            pollMultipleChoice: false))))
        let deleted = try response(client.request(StatusEndpoint.delete(id: posted.id)))

        XCTAssertEqual(posted.account.id, accountID)
        XCTAssertTrue(posted.content.attributed.string.contains(text))
        XCTAssertEqual(deleted.id, posted.id)
    }

    private func loopbackURL(_ value: String) throws -> URL {
        var url = try XCTUnwrap(URLComponents(string: value))
        guard url.scheme == "http",
              url.host == "127.0.0.1" || url.host == "localhost",
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.path.isEmpty || url.path == "/" else {
            throw URLError(.badURL)
        }
        url.host = "127.0.0.1"
        return try XCTUnwrap(url.url)
    }

    private func response<T>(_ publisher: AnyPublisher<T, Error>) throws -> T {
        let completed = expectation(description: "Received API response")
        var value: T?
        var failure: Error?
        let subscription = publisher.sink { result in
            if case let .failure(error) = result {
                failure = error
            }
            completed.fulfill()
        } receiveValue: {
            value = $0
        }
        defer { subscription.cancel() }

        guard XCTWaiter.wait(for: [completed], timeout: 12) == .completed else {
            throw URLError(.timedOut)
        }
        if let failure = failure {
            throw failure
        }
        return try XCTUnwrap(value)
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession,
                    task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

private final class TrendingTagsStub: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let status: Int
        let body: String
        switch (url.path, url.host) {
        case ("/api/v1/trends/tags", "modern.example.invalid"):
            status = 200
            body = #"[{"name":"modern","url":"https://example.invalid/tags/modern","history":[]}]"#
        case ("/api/v1/trends/tags", "legacy.example.invalid"):
            status = 404
            body = #"{"error":"Not found"}"#
        case ("/api/v1/trends/tags", "error.example.invalid"):
            status = 500
            body = #"{"error":"Trends unavailable"}"#
        case ("/api/v1/trends", _):
            status = 200
            body = #"[{"name":"legacy","url":"https://example.invalid/tags/legacy"}]"#
        default:
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }

        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
