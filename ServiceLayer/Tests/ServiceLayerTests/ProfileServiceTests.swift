// Copyright © 2020 Metabolist. All rights reserved.

import Combine
import DB
import Foundation
import MastodonAPI
import MastodonAPIStubs
import MockKeychain
@testable import ServiceLayer
import ServiceLayerMocks
import XCTest

final class ProfileServiceTests: XCTestCase {
    func testUnavailableRelationshipDoesNotPreventLoadingTheAccount() throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProfileURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = MastodonAPIClient(
            session: session, instanceURL: try XCTUnwrap(URL(string: "https://profile.example.invalid")))
        let database = try ContentDatabase(id: UUID(), useHomeTimelineLastReadId: false, inMemory: true,
                                           sharedContainerURL: nil, keychain: MockKeychain.self)
        let service = ProfileService(id: "13179", environment: .mock(session: session),
                                     mastodonAPIClient: client, contentDatabase: database)

        let published = expectation(description: "The profile publishes the account without a relationship")
        let fetched = expectation(description: "The profile fetch finishes despite the relationship error")
        let observation = service.profilePublisher.first().sink { completion in
            if case let .failure(error) = completion { XCTFail(String(describing: error)) }
        } receiveValue: { profile in
            XCTAssertEqual(profile.account.id, "13179")
            XCTAssertNil(profile.relationship)
            published.fulfill()
        }
        let fetch = service.fetchProfile().sink { completion in
            if case let .failure(error) = completion { XCTFail(String(describing: error)) }
            fetched.fulfill()
        } receiveValue: { _ in }

        withExtendedLifetime((observation, fetch)) {
            wait(for: [published, fetched], timeout: 5)
        }
    }
}

private final class ProfileURLProtocol: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let code: Int
        let body: Data
        switch url.path {
        case "/api/v1/accounts/13179":
            (code, body) = (200, StubData.account)
        case "/api/v1/accounts/relationships":
            (code, body) = (503, Data("{\"error\":\"Relationship temporarily unavailable\"}".utf8))
        default:
            (code, body) = (200, Data("[]".utf8))
        }

        let response = HTTPURLResponse(url: url, statusCode: code, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
