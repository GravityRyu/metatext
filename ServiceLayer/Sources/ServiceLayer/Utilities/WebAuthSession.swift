// Copyright © 2020 Metabolist. All rights reserved.

import AuthenticationServices
import Combine
import Foundation

public protocol WebAuthSession: AnyObject {
    init(url URL: URL,
         callbackURLScheme: String?,
         completionHandler: @escaping WebAuthSessionCompletionHandler)
    var presentationContextProvider: WebAuthPresentationContextProviding? { get set }
    @discardableResult func start() -> Bool
}

extension WebAuthSession {
    static func publisher(
        url: URL,
        callbackURLScheme: String?,
        presentationAnchor: WebAuthPresentationAnchor?) -> AnyPublisher<URL, Error> {
        Future<URL, Error> { promise in
            DispatchQueue.main.async {
                let provider = presentationAnchor.map { WebAuthSessionContextProvider(anchor: $0) }
                let webAuthSession = Self(
                    url: url,
                    callbackURLScheme: callbackURLScheme) { oauthCallbackURL, error in
                    // ASWebAuthenticationSession holds its provider weakly.
                    defer { withExtendedLifetime(provider) {} }

                    if let error = error {
                        promise(.failure(error))
                    } else if let oauthCallbackURL = oauthCallbackURL {
                        promise(.success(oauthCallbackURL))
                    } else {
                        promise(.failure(URLError(.unknown)))
                    }
                }

                webAuthSession.presentationContextProvider = provider
                if !webAuthSession.start() {
                    promise(.failure(AuthenticationError.sessionCouldNotStart))
                }
            }
        }
        .eraseToAnyPublisher()
    }
}

final class WebAuthSessionContextProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let anchor: ASPresentationAnchor

    init(anchor: ASPresentationAnchor) {
        self.anchor = anchor
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        anchor
    }
}

public typealias WebAuthPresentationAnchor = ASPresentationAnchor
public typealias WebAuthSessionCompletionHandler = ASWebAuthenticationSession.CompletionHandler
public typealias WebAuthSessionError = ASWebAuthenticationSessionError
public typealias WebAuthPresentationContextProviding = ASWebAuthenticationPresentationContextProviding
public typealias LiveWebAuthSession = ASWebAuthenticationSession

extension LiveWebAuthSession: WebAuthSession {}
