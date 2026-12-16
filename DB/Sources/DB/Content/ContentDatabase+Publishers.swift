// Copyright © 2020 Metabolist. All rights reserved.

import Combine
import Foundation
import GRDB
import Mastodon

public extension ContentDatabase {
    func contextPublisher(id: Status.Id) -> AnyPublisher<[CollectionSection], Error> {
        ValueObservation.tracking(
            ContextItemsInfo.request(StatusRecord.filter(StatusRecord.Columns.id == id)).fetchOne)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .combineLatest(activeFiltersPublisher)
            .map { $0?.items(filters: $1) }
            .replaceNil(with: [])
            .eraseToAnyPublisher()
    }

    func accountListPublisher(
        id: AccountList.Id,
        configuration: CollectionItem.AccountConfiguration) -> AnyPublisher<[CollectionSection], Error> {
        ValueObservation.tracking(
            AccountListItemsInfo.request(AccountList.filter(AccountList.Columns.id == id)).fetchOne)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .map {
                $0?.accountAndRelationshipInfos.map {
                    CollectionItem.account(.init(info: $0.accountInfo), configuration, $0.relationship)
                }
            }
            .replaceNil(with: [])
            .map { [CollectionSection(items: $0)] }
            .eraseToAnyPublisher()
    }

    func listsPublisher() -> AnyPublisher<[Timeline], Error> {
        ValueObservation.tracking(TimelineRecord.filter(TimelineRecord.Columns.listId != nil)
                                    .order(TimelineRecord.Columns.listTitle.asc)
                                    .fetchAll)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .tryMap { $0.map(Timeline.init(record:)).compactMap { $0 } }
            .eraseToAnyPublisher()
    }

    func expiredFiltersPublisher() -> AnyPublisher<[Filter], Error> {
        ValueObservation.tracking { try Filter.filter(Filter.Columns.expiresAt < Date()).fetchAll($0) }
            .removeDuplicates()
            .publisher(in: databaseReader)
            .eraseToAnyPublisher()
    }

    func profilePublisher(id: Account.Id) -> AnyPublisher<Profile, Error> {
        ValueObservation.tracking(ProfileInfo.request(AccountRecord.filter(AccountRecord.Columns.id == id)).fetchOne)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .compactMap { $0 }
            .map(Profile.init(info:))
            .eraseToAnyPublisher()
    }

    func relationshipPublisher(id: Account.Id) -> AnyPublisher<Relationship, Error> {
        ValueObservation.tracking(Relationship.filter(Relationship.Columns.id == id).fetchOne)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .compactMap { $0 }
            .eraseToAnyPublisher()
    }

    func publisher(results: Results, limit: Int?) -> AnyPublisher<[CollectionSection], Error> {
        let accountIds = results.accounts.map(\.id)
        let statusIds = results.statuses.map(\.id)

        return ValueObservation.tracking { db -> ([AccountAndRelationshipInfo], [StatusInfo]) in
            (try AccountAndRelationshipInfo.request(
                AccountRecord.filter(accountIds.contains(AccountRecord.Columns.id)))
                .fetchAll(db),
            try StatusInfo.request(
                StatusRecord.filter(statusIds.contains(StatusRecord.Columns.id)))
                .fetchAll(db))
        }
        .publisher(in: databaseReader)
        .map { accountAndRelationshipInfos, statusInfos in
            var accounts = accountAndRelationshipInfos.sorted {
                accountIds.firstIndex(of: $0.accountInfo.record.id) ?? 0
                    < accountIds.firstIndex(of: $1.accountInfo.record.id) ?? 0
            }
            .map { CollectionItem.account(.init(info: $0.accountInfo), .withoutNote, $0.relationship) }

            if let limit = limit, accounts.count >= limit {
                accounts.append(.moreResults(.init(scope: .accounts)))
            }

            var statuses = statusInfos.sorted {
                statusIds.firstIndex(of: $0.record.id) ?? 0
                    < statusIds.firstIndex(of: $1.record.id) ?? 0
            }
            .map {
                CollectionItem.status(
                    .init(info: $0),
                    .init(showContentToggled: $0.showContentToggled,
                          showAttachmentsToggled: $0.showAttachmentsToggled),
                    $0.reblogRelationship ?? $0.relationship)
            }

            if let limit = limit, statuses.count >= limit {
                statuses.append(.moreResults(.init(scope: .statuses)))
            }

            var hashtags = results.hashtags.map(CollectionItem.tag)

            if let limit = limit, hashtags.count >= limit {
                hashtags.append(.moreResults(.init(scope: .tags)))
            }

            return [.init(items: accounts, searchScope: .accounts),
                    .init(items: statuses, searchScope: .statuses),
                    .init(items: hashtags, searchScope: .tags)]
                .filter { !$0.items.isEmpty }
        }
        .removeDuplicates()
        .eraseToAnyPublisher()
    }

    func notificationsPublisher(
        excludeTypes: Set<MastodonNotification.NotificationType>) -> AnyPublisher<[CollectionSection], Error> {
        ValueObservation.tracking(
            NotificationInfo.request(
                NotificationRecord.order(NotificationRecord.Columns.createdAt.desc)
                    .filter(!excludeTypes.map(\.rawValue).contains(NotificationRecord.Columns.type))).fetchAll)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .map { [.init(items: $0.map {
                let configuration: CollectionItem.StatusConfiguration?

                if $0.record.type == .mention, let statusInfo = $0.statusInfo {
                    configuration = CollectionItem.StatusConfiguration(
                        showContentToggled: statusInfo.showContentToggled,
                        showAttachmentsToggled: statusInfo.showAttachmentsToggled)
                } else {
                    configuration = nil
                }

                return .notification(MastodonNotification(info: $0), configuration)
            })] }
            .eraseToAnyPublisher()
    }

    func conversationsPublisher() -> AnyPublisher<[Conversation], Error> {
        ValueObservation.tracking(ConversationInfo.request(ConversationRecord.all()).fetchAll)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .map {
                $0.sorted { $0.lastStatusInfo.record.createdAt > $1.lastStatusInfo.record.createdAt }
                    .map(Conversation.init(info:))
            }
            .eraseToAnyPublisher()
    }

    func instancePublisher(uri: String) -> AnyPublisher<Instance, Error> {
        ValueObservation.tracking(
            InstanceInfo.request(InstanceRecord.filter(InstanceRecord.Columns.uri == uri)).fetchOne)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .compactMap { $0 }
            .map(Instance.init(info:))
            .eraseToAnyPublisher()
    }

    func announcementCountPublisher() -> AnyPublisher<(total: Int, unread: Int), Error> {
        ValueObservation.tracking(Announcement.fetchCount)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .combineLatest(ValueObservation.tracking(Announcement.filter(Announcement.Columns.read == false).fetchCount)
                            .removeDuplicates()
                            .publisher(in: databaseReader))
            .map { (total: $0, unread: $1) }
            .eraseToAnyPublisher()
    }

    func announcementsPublisher() -> AnyPublisher<[CollectionSection], Error> {
        ValueObservation.tracking(Announcement.order(Announcement.Columns.publishedAt).fetchAll)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .map { [CollectionSection(items: $0.map(CollectionItem.announcement))] }
            .eraseToAnyPublisher()
    }

    func pickerEmojisPublisher() -> AnyPublisher<[Emoji], Error> {
        ValueObservation.tracking(
            Emoji.filter(Emoji.Columns.visibleInPicker == true)
                .order(Emoji.Columns.shortcode.asc)
                .fetchAll)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .eraseToAnyPublisher()
    }

    func customEmojisPublisher() -> AnyPublisher<[Emoji], Error> {
        ValueObservation.tracking(Emoji.order(Emoji.Columns.shortcode.asc).fetchAll)
            .removeDuplicates()
            .publisher(in: databaseReader)
            .eraseToAnyPublisher()
    }

    func emojiUses(limit: Int) -> AnyPublisher<[EmojiUse], Error> {
        databaseReader.readPublisher(value: EmojiUse.all().order(EmojiUse.Columns.count.desc).limit(limit).fetchAll)
            .eraseToAnyPublisher()
    }
}
