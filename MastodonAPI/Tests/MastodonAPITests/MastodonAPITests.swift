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

    func testTrendingTagsFallsBackWhenModernEndpointReturnsNotFound() throws {
        let tags = try requestStubbedTrendingTags(host: "legacy.example.invalid")

        XCTAssertEqual(tags.map(\.name), ["legacy"])
    }

    func testTrendingTagsDoesNotFallBackOnServerError() {
        XCTAssertThrowsError(try requestStubbedTrendingTags(host: "error.example.invalid")) { error in
            XCTAssertEqual((error as? APIError)?.error, "Trends unavailable")
        }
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
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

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
