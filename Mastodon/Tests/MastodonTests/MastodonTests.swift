@testable import Mastodon
import XCTest

final class MastodonTests: XCTestCase {
    func testHiddenPollCountsDoNotReportParticipation() throws {
        let json = """
            {
              "id": "01FBYKMD1KBMJ0W6JF1YZ3VY5D",
              "expires_at": "2026-12-16T12:00:00Z",
              "expired": false,
              "multiple": false,
              "votes_count": 1,
              "voters_count": null,
              "voted": true,
              "own_votes": [0],
              "options": [
                {"title": "FreeBSD", "votes_count": null},
                {"title": "macOS", "votes_count": null}
              ],
              "emojis": []
            }
            """
        let poll = try MastodonDecoder().decode(Poll.self, from: Data(json.utf8))

        XCTAssertEqual(poll.options.map(\.title), ["FreeBSD", "macOS"])
        XCTAssertTrue(poll.options.allSatisfy { $0.votesCount == nil })
        XCTAssertEqual(poll.ownVotes, [0])
        XCTAssertNil(poll.participationCount)
    }

    func testVisiblePollPreservesZeroVotes() throws {
        let json = """
            {
              "id": "42",
              "expires_at": null,
              "expired": true,
              "multiple": false,
              "votes_count": 0,
              "options": [{"title": "FreeBSD", "votes_count": 0}],
              "emojis": []
            }
            """
        let poll = try MastodonDecoder().decode(Poll.self, from: Data(json.utf8))

        XCTAssertEqual(poll.options.first?.votesCount, 0)
        XCTAssertEqual(poll.participationCount, 0)
    }

    func testPushNotificationAcceptsStringAndIntegerIDs() throws {
        let ulid = "01FBYKMD1KBMJ0W6JF1YZ3VY5D"
        for (encodedID, expectedID) in [("\"\(ulid)\"", ulid), ("123456789", "123456789")] {
            let json = """
                {
                  "notification_id": \(encodedID),
                  "notification_type": "mention",
                  "title": "A mention",
                  "body": "Hello",
                  "icon": "https://example.com/avatar.png",
                  "preferred_locale": "en",
                  "access_token": "example-token"
                }
                """
            let notification = try MastodonDecoder().decode(PushNotification.self, from: Data(json.utf8))

            XCTAssertEqual(notification.notificationId, expectedID)
            XCTAssertEqual(notification.notificationType, .mention)
        }
    }
}
