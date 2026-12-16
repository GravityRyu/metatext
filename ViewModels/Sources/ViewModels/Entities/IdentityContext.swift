// Copyright © 2020 Metabolist. All rights reserved.

import Combine
import Foundation
import Mastodon
import ServiceLayer

public final class IdentityContext: ObservableObject {
    @Published private(set) public var identity: Identity
    @Published private(set) public var authenticatedOtherIdentities = [Identity]()
    @Published public var appPreferences: AppPreferences
    @Published private(set) var customEmojiCatalog = [String: Emoji]()
    let service: IdentityService
    let supportsRemotePushNotifications: Bool

    init(identity: Identity,
         publisher: AnyPublisher<Identity, Never>,
         service: IdentityService,
         environment: AppEnvironment) {
        self.identity = identity
        self.service = service
        supportsRemotePushNotifications = environment.supportsRemotePushNotifications
        appPreferences = AppPreferences(environment: environment)

        DispatchQueue.main.async {
            publisher.dropFirst().assign(to: &self.$identity)
            service.otherAuthenticatedIdentitiesPublisher()
                .replaceError(with: [])
                .assign(to: &self.$authenticatedOtherIdentities)
            service.cachedCustomEmojisPublisher()
                .map(Emoji.index)
                .replaceError(with: [:])
                .assign(to: &self.$customEmojiCatalog)
        }
    }
}
