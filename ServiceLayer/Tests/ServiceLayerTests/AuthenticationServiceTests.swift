// Copyright © 2020 Metabolist. All rights reserved.

import Combine
import CombineExpectations
@testable import ServiceLayer
@testable import ServiceLayerMocks
import XCTest

final class AuthenticationServiceTests: XCTestCase {
    func testAuthentication() throws {
        let sut = AuthenticationService(url: URL(string: "https://mastodon.social")!, environment: .mock())
        let authenticationRecorder = sut.authenticate().record()
        let (appAuthorization, accessToken) = try wait(for: authenticationRecorder.next(), timeout: 1)

        XCTAssertEqual(appAuthorization.clientId, "AUTHORIZATION_CLIENT_ID_STUB_VALUE")
        XCTAssertEqual(appAuthorization.clientSecret, "AUTHORIZATION_CLIENT_SECRET_STUB_VALUE")
        XCTAssertEqual(accessToken.accessToken, "ACCESS_TOKEN_STUB_VALUE")
    }

    func testAuthenticationFailsWhenBrowserSessionCannotStart() {
        let environment = AppEnvironment.mock(webAuthSessionType: FailingStartWebAuthSession.self)
        let sut = AuthenticationService(url: URL(string: "https://mastodon.social")!, environment: environment)
        let completion = expectation(description: "Failed browser start completes authentication")
        let cancellable = sut.authenticate().sink { result in
            if case .failure(AuthenticationError.sessionCouldNotStart) = result {
                completion.fulfill()
            } else {
                XCTFail("Expected the browser start error, received \(result)")
            }
        } receiveValue: { _ in
            XCTFail("Authentication unexpectedly succeeded")
        }

        withExtendedLifetime(cancellable) {
            wait(for: [completion], timeout: 2)
        }
    }
}

private final class FailingStartWebAuthSession: WebAuthSession {
    var presentationContextProvider: WebAuthPresentationContextProviding?

    init(url: URL, callbackURLScheme: String?, completionHandler: @escaping WebAuthSessionCompletionHandler) {}

    func start() -> Bool {
        XCTAssertTrue(Thread.isMainThread)
        return false
    }
}

final class AuthenticatedWebViewServiceTests: XCTestCase {
    private struct SettingsRoute {
        let host: String
        let page: AuthenticatedWebViewService.SettingsPage
        let path: String
    }

    func testSettingsRoutesUseIdentityOriginAndDetectGoToSocial() throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SettingsNodeInfoURLProtocol.self]
        configuration.httpAdditionalHeaders = ["Authorization": "Bearer fixture"]
        let service = AuthenticatedWebViewService(environment: .mock(session: URLSession(configuration: configuration)))

        let routes: [SettingsRoute] = [
            .init(host: "gts.example", page: .profile, path: "/settings/user/profile"),
            .init(host: "gts.example", page: .account, path: "/settings/user/account"),
            .init(host: "mastodon.example", page: .profile, path: "/settings/profile"),
            .init(host: "mastodon.example", page: .account, path: "/auth/edit"),
            .init(host: "unavailable.example", page: .profile, path: "/settings/profile"),
            .init(host: "unavailable.example", page: .account, path: "/auth/edit")
        ]

        for route in routes {
            let origin = "https://\(route.host):8443"
            let instanceURL = try XCTUnwrap(URL(string: "\(origin)/ignored?mode=ignored#fragment"))
            let recorder = service.settingsURLPublisher(instanceURL: instanceURL, page: route.page).record()
            XCTAssertEqual(try wait(for: recorder.next(), timeout: 2).absoluteString, origin + route.path)
        }
    }
}

private final class SettingsNodeInfoURLProtocol: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        XCTAssertEqual(url.path, "/nodeinfo/2.0")
        XCTAssertEqual(url.port, 8443)
        XCTAssertNil(url.query)
        XCTAssertNil(url.fragment)
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))

        let available = url.host != "unavailable.example"
        let software = url.host == "gts.example" ? "gotosocial" : "mastodon"
        let response = HTTPURLResponse(url: url, statusCode: available ? 200 : 404,
                                       httpVersion: nil, headerFields: nil)!
        let body = Data("{\"software\":{\"name\":\"\(software)\"}}".utf8)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
