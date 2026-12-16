// Copyright © 2020 Metabolist. All rights reserved.

import Mastodon
import UIKit
import ViewModels

struct ImagePrefetchURLs {
    var avatars = Set<URL>()
    var media = Set<URL>()

    mutating func formUnion(_ other: Self) {
        avatars.formUnion(other.avatars)
        media.formUnion(other.media)
    }
}

extension CollectionItem {
    static let cellClasses = [
        StatusTableViewCell.self,
        AccountTableViewCell.self,
        LoadMoreTableViewCell.self,
        NotificationTableViewCell.self,
        ConversationTableViewCell.self,
        TagTableViewCell.self,
        AnnouncementTableViewCell.self,
        ContentCardTableViewCell.self]

    var cellClass: AnyClass {
        switch self {
        case .status:
            return StatusTableViewCell.self
        case .account:
            return AccountTableViewCell.self
        case .loadMore:
            return LoadMoreTableViewCell.self
        case let .notification(notification, statusConfiguration):
            return notification.status == nil || statusConfiguration == nil
                ? NotificationTableViewCell.self
                : StatusTableViewCell.self
        case .conversation:
            return ConversationTableViewCell.self
        case .tag:
            return TagTableViewCell.self
        case .announcement:
            return AnnouncementTableViewCell.self
        case .moreResults:
            return ContentCardTableViewCell.self
        }
    }

    func estimatedHeight(width: CGFloat, identityContext: IdentityContext) -> CGFloat {
        switch self {
        case let .status(status, configuration, _):
            return StatusView.estimatedHeight(
                width: width,
                identityContext: identityContext,
                status: status,
                configuration: configuration)
        case let .account(account, configuration, _):
            return AccountView.estimatedHeight(width: width, account: account, configuration: configuration)
        case .loadMore:
            return LoadMoreView.estimatedHeight
        case let .notification(notification, configuration):
            if let status = notification.status, let configuration = configuration {
                return StatusView.estimatedHeight(width: width,
                                                  identityContext: identityContext,
                                                  status: status,
                                                  configuration: configuration)
            }
            return NotificationView.estimatedHeight(
                width: width,
                identityContext: identityContext,
                notification: notification,
                configuration: configuration)
        case let .conversation(conversation):
            return ConversationView.estimatedHeight(
                width: width,
                identityContext: identityContext,
                conversation: conversation)
        case let .tag(tag):
            return TagView.estimatedHeight(width: width, tag: tag)
        case let .announcement(announcement):
            return AnnouncementView.estimatedHeight(width: width, announcement: announcement)
        case .moreResults:
            return UITableView.automaticDimension
        }
    }

    @MainActor
    func mediaPrefetchURLs(identityContext: IdentityContext) -> ImagePrefetchURLs {
        switch self {
        case let .status(status, _, _):
            return status.mediaPrefetchURLs(identityContext: identityContext)
        case let .account(account, _, _):
            return account.mediaPrefetchURLs(identityContext: identityContext)
        case let .notification(notification, _):
            var urls = notification.account.mediaPrefetchURLs(identityContext: identityContext)

            if let status = notification.status {
                urls.formUnion(status.mediaPrefetchURLs(identityContext: identityContext))
            }

            return urls
        case let .conversation(conversation):
            return conversation.accounts.reduce(into: ImagePrefetchURLs()) {
                $0.formUnion($1.mediaPrefetchURLs(identityContext: identityContext))
            }
        default:
            return ImagePrefetchURLs()
        }
    }
}

private extension Account {
    @MainActor
    func mediaPrefetchURLs(identityContext: IdentityContext) -> ImagePrefetchURLs {
        var urls = ImagePrefetchURLs()
        urls.media.formUnion(emojis.map {
            (identityContext.appPreferences.animateCustomEmojis ? $0.url : $0.staticUrl).url
        })

        if let avatarURL = AvatarImageView.prefetchURL(
            for: avatarRequest(animates: identityContext.appPreferences.animateAvatars == .everywhere)) {
            urls.avatars.insert(avatarURL)
        }

        return urls
    }
}

private extension Status {
    @MainActor
    func mediaPrefetchURLs(identityContext: IdentityContext) -> ImagePrefetchURLs {
        var urls = displayStatus.account.mediaPrefetchURLs(identityContext: identityContext)
        urls.media.formUnion(displayStatus.mediaAttachments.compactMap(\.previewUrl?.url))
        urls.media.formUnion(displayStatus.emojis.map {
            (identityContext.appPreferences.animateCustomEmojis ? $0.url : $0.staticUrl).url
        })

        if reblog != nil,
           let rebloggerAvatarURL = AvatarImageView.prefetchURL(
               for: account.avatarRequest(animates: identityContext.appPreferences.animateAvatars == .everywhere)) {
            urls.avatars.insert(rebloggerAvatarURL)
        }

        return urls
    }
}
