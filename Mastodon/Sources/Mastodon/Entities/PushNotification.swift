// Copyright © 2020 Metabolist. All rights reserved.

import Foundation

public struct PushNotification: Codable {
    public let accessToken: String
    public let body: String
    public let title: String
    public let icon: UnicodeURL
    public let notificationId: MastodonNotification.Id
    public let notificationType: MastodonNotification.NotificationType
    public let preferredLocale: String

    private enum CodingKeys: String, CodingKey {
        case accessToken, body, title, icon, notificationId, notificationType, preferredLocale
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accessToken = try container.decode(String.self, forKey: .accessToken)
        body = try container.decode(String.self, forKey: .body)
        title = try container.decode(String.self, forKey: .title)
        icon = try container.decode(UnicodeURL.self, forKey: .icon)
        notificationType = try container.decode(MastodonNotification.NotificationType.self, forKey: .notificationType)
        preferredLocale = try container.decode(String.self, forKey: .preferredLocale)

        do {
            notificationId = try container.decode(String.self, forKey: .notificationId)
        } catch DecodingError.typeMismatch {
            notificationId = try String(container.decode(Int.self, forKey: .notificationId))
        }
    }
}
