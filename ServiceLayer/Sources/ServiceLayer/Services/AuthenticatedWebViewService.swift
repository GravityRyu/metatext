// Copyright © 2020 Metabolist. All rights reserved.

import Combine
import Foundation

public struct AuthenticatedWebViewService {
    public enum SettingsPage {
        case profile
        case account
    }

    private let environment: AppEnvironment

    public init(environment: AppEnvironment) {
        self.environment = environment
    }
}

public extension AuthenticatedWebViewService {
    func settingsPublisher(
        instanceURL: URL,
        page: SettingsPage,
        presentationAnchor: WebAuthPresentationAnchor
    ) -> AnyPublisher<URL, Error> {
        settingsURLPublisher(instanceURL: instanceURL, page: page)
            .flatMap { [weak presentationAnchor] url -> AnyPublisher<URL, Error> in
                guard let presentationAnchor = presentationAnchor else {
                    return Fail(error: AuthenticationError.sessionCouldNotStart).eraseToAnyPublisher()
                }

                return environment.webAuthSessionType.publisher(
                    url: url,
                    callbackURLScheme: nil,
                    presentationAnchor: presentationAnchor)
            }
            .eraseToAnyPublisher()
    }
}

extension AuthenticatedWebViewService {
    func settingsURLPublisher(instanceURL: URL, page: SettingsPage) -> AnyPublisher<URL, Error> {
        guard var origin = URLComponents(url: instanceURL, resolvingAgainstBaseURL: false),
              origin.scheme == "https" || origin.scheme == "http",
              origin.host != nil,
              origin.user == nil, origin.password == nil else {
            return Fail(error: URLError(.badURL)).eraseToAnyPublisher()
        }

        origin.path = "/nodeinfo/2.0"
        origin.query = nil
        origin.fragment = nil
        guard let nodeInfoURL = origin.url else {
            return Fail(error: URLError(.badURL)).eraseToAnyPublisher()
        }

        let instanceOrigin = origin
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = environment.session.configuration.protocolClasses
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 3
        let session = URLSession(configuration: configuration, delegate: NodeInfoRedirectDelegate(), delegateQueue: nil)

        return session.dataTaskPublisher(for: URLRequest(url: nodeInfoURL, timeoutInterval: 3))
            .map { data, response -> Bool in
                guard let response = response as? HTTPURLResponse, response.statusCode == 200,
                      let nodeInfo = try? JSONDecoder().decode(NodeInfo.self, from: data) else {
                    return false
                }

                return nodeInfo.software.name == "gotosocial"
            }
            .replaceError(with: false)
            .tryMap { isGoToSocial in
                var components = instanceOrigin
                components.path = page.path(isGoToSocial: isGoToSocial)
                guard let url = components.url else { throw URLError(.badURL) }
                return url
            }
            .handleEvents(
                receiveCompletion: { _ in session.finishTasksAndInvalidate() },
                receiveCancel: { session.invalidateAndCancel() })
            .eraseToAnyPublisher()
    }
}

private extension AuthenticatedWebViewService {
    struct NodeInfo: Decodable {
        let software: NodeInfoSoftware
    }

    struct NodeInfoSoftware: Decodable {
        let name: String
    }
}

private extension AuthenticatedWebViewService.SettingsPage {
    func path(isGoToSocial: Bool) -> String {
        switch self {
        case .profile: return isGoToSocial ? "/settings/user/profile" : "/settings/profile"
        case .account: return isGoToSocial ? "/settings/user/account" : "/auth/edit"
        }
    }
}

private final class NodeInfoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession,
                    task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
