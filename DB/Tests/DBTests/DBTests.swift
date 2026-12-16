// Copyright © 2020 Metabolist. All rights reserved.

import Combine
@testable import DB
import Foundation
import GRDB
import Mastodon
import MockKeychain
import XCTest

final class DBTests: XCTestCase {
    func testSharedDatabaseUsesDBUnderTheGroupRoot() throws {
        let groupRoot = try makeTemporaryDirectory()
        let fileURL = try FileManager.default.databaseDirectoryURL(
            name: "database",
            sharedContainerURL: groupRoot)

        XCTAssertEqual(fileURL, groupRoot.appendingPathComponent("DB/database"))
    }

    func testPrivateDatabaseRemainsEncryptedAfterReopening() throws {
        let applicationSupport = try makeTemporaryDirectory()
        let fileManager = TemporaryApplicationSupportFileManager(applicationSupport: applicationSupport)
        let fileURL = try fileManager.databaseDirectoryURL(name: "database", sharedContainerURL: nil)
        XCTAssertEqual(fileURL, applicationSupport.appendingPathComponent("DB/database"))

        let passphrase = "x'\(String(repeating: "12", count: 48))'"
        let wrongPassphrase = "x'\(String(repeating: "34", count: 48))'"
        let sentinel = "metatext-private-database-encryption-sentinel"
        var migrator = DatabaseMigrator()
        migrator.registerMigration("create secrets table") { db in
            try db.execute(sql: "CREATE TABLE secrets (value TEXT NOT NULL)")
        }

        do {
            let pool = try DatabasePool.withFileCoordinator(url: fileURL, migrator: migrator) { passphrase }
            try pool.write { db in
                try db.execute(sql: "INSERT INTO secrets VALUES (?)", arguments: [sentinel])
            }
        }

        do {
            let pool = try DatabasePool.withFileCoordinator(url: fileURL, migrator: migrator) { passphrase }
            let value = try pool.read { try String.fetchOne($0, sql: "SELECT value FROM secrets") }
            XCTAssertEqual(value, sentinel)
        }

        XCTAssertThrowsError(
            try DatabasePool.withFileCoordinator(url: fileURL, migrator: migrator) { wrongPassphrase })
        XCTAssertThrowsError(try readWithoutKey(fileURL))

        let directory = fileURL.deletingLastPathComponent()
        let files = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        XCTAssertTrue(files.contains { $0.lastPathComponent == fileURL.lastPathComponent })
        for file in files {
            XCTAssertNil(try Data(contentsOf: file).range(of: Data(sentinel.utf8)), file.lastPathComponent)
        }
    }

    func testIdentityAndContentStoresReopenFromDisk() throws {
        let root = try makeTemporaryDirectory()
        let id = UUID()
        let instanceURL = try XCTUnwrap(URL(string: "https://mastodon.example"))
        let list = List(id: UUID().uuidString, title: "Saved list")

        func openStores() throws -> (IdentityDatabase, ContentDatabase) {
            let identities = try IdentityDatabase(
                inMemory: false, sharedContainerURL: root, keychain: MockKeychain.self)
            let content = try ContentDatabase(
                id: id, useHomeTimelineLastReadId: false, inMemory: false,
                sharedContainerURL: root, keychain: MockKeychain.self)
            return (identities, content)
        }

        do {
            let (identities, content) = try openStores()
            try awaitWrite(identities.createIdentity(
                id: id, url: instanceURL, authenticated: true, pending: false))
            try awaitWrite(content.createList(list))
        }

        let (identities, content) = try openStores()
        let mostRecentID = try awaitValue(identities.immediateMostRecentlyUsedIdentityIdPublisher())
        XCTAssertEqual(mostRecentID, id)
        let identity = try awaitValue(identities.identityPublisher(id: id, immediate: true))
        XCTAssertEqual(identity.url, instanceURL)
        XCTAssertTrue(identity.authenticated)
        XCTAssertFalse(identity.pending)
        XCTAssertEqual(try awaitValue(content.listsPublisher()), [.list(list)])
    }

    func testCustomEmojiCatalogObservesUpdatesAndCanBeReadOfflineAfterReopen() throws {
        let root = try makeTemporaryDirectory()
        let id = UUID()

        func openStore() throws -> ContentDatabase {
            try ContentDatabase(id: id,
                                useHomeTimelineLastReadId: false,
                                inMemory: false,
                                sharedContainerURL: root,
                                keychain: MockKeychain.self)
        }

        let json = """
            [{"shortcode":"retired", "url":"https://example.invalid/retired.gif", "visible_in_picker":false}]
            """
        let catalog = try MastodonDecoder().decode(Emoji.ImageCollection.self, from: Data(json.utf8)).wrappedValue

        do {
            let content = try openStore()
            let initial = expectation(description: "The uncached catalog is empty")
            let updated = expectation(description: "The database observer receives the cached emoji")
            let subscription = content.customEmojisPublisher().prefix(2).sink { completion in
                if case let .failure(error) = completion { XCTFail(String(describing: error)) }
            } receiveValue: { emojis in
                if emojis.isEmpty {
                    initial.fulfill()
                } else {
                    XCTAssertEqual(emojis, catalog)
                    updated.fulfill()
                }
            }
            wait(for: [initial], timeout: 5)
            try awaitWrite(content.update(emojis: catalog))
            withExtendedLifetime(subscription) { wait(for: [updated], timeout: 5) }
            XCTAssertTrue(try awaitValue(content.pickerEmojisPublisher()).isEmpty)
        }

        let reopened = try openStore()
        XCTAssertEqual(try awaitValue(reopened.customEmojisPublisher()), catalog)
    }

    func testMissingAvatarURLsSurviveIdentityAndProfileDatabaseReopen() throws {
        let root = try makeTemporaryDirectory()
        let id = UUID()
        let instanceURL = try XCTUnwrap(URL(string: "https://example.invalid"))
        let json = """
            {
              "id":"123", "username":"reader", "acct":"reader", "display_name":"Reader", "locked":false,
              "created_at":"2026-12-16T10:00:00.000Z", "followers_count":0, "following_count":0,
              "statuses_count":0, "note":"", "url":"https://example.invalid/@reader", "avatar":null,
              "avatar_static":"not-an-absolute-url", "header":"https://example.invalid/banner.png",
              "header_static":"https://example.invalid/banner.png", "fields":[]
            }
            """
        let account = try MastodonDecoder().decode(Account.self, from: Data(json.utf8))

        func openStores() throws -> (IdentityDatabase, ContentDatabase) {
            let identities = try IdentityDatabase(
                inMemory: false, sharedContainerURL: root, keychain: MockKeychain.self)
            let content = try ContentDatabase(id: id,
                                              useHomeTimelineLastReadId: false,
                                              inMemory: false,
                                              sharedContainerURL: root,
                                              keychain: MockKeychain.self)
            return (identities, content)
        }

        do {
            let (identities, content) = try openStores()
            try awaitWrite(identities.createIdentity(id: id, url: instanceURL, authenticated: true, pending: false))
            try awaitWrite(identities.updateAccount(account, id: id))
            try awaitWrite(content.insert(accounts: [account]))
        }

        let (identities, content) = try openStores()
        let savedIdentity = try awaitValue(identities.identityPublisher(id: id, immediate: true))
        let profile = try awaitValue(content.profilePublisher(id: account.id))
        XCTAssertEqual(savedIdentity.account?.id, account.id)
        XCTAssertTrue(savedIdentity.avatarRequest(animates: true).urls.isEmpty)
        XCTAssertEqual(savedIdentity.account?.avatar, account.avatar)
        XCTAssertEqual(profile.account.avatarStatic, account.avatarStatic)
        XCTAssertTrue(profile.account.avatarRequest(animates: false).urls.isEmpty)
    }

    private func awaitWrite(_ publisher: AnyPublisher<Never, Error>) throws {
        let finished = expectation(description: "Database write completed")
        var writeError: Error?
        let subscription = publisher.sink { completion in
            if case let .failure(error) = completion {
                writeError = error
            }
            finished.fulfill()
        } receiveValue: { _ in }
        withExtendedLifetime(subscription) { wait(for: [finished], timeout: 5) }
        if let writeError = writeError { throw writeError }
    }

    private func awaitValue<Value>(_ publisher: AnyPublisher<Value, Error>) throws -> Value {
        let finished = expectation(description: "Database read completed")
        var result: Result<Value, Error>?
        let subscription = publisher.first().sink { completion in
            if case let .failure(error) = completion {
                result = .failure(error)
            }
            finished.fulfill()
        } receiveValue: { result = .success($0) }
        withExtendedLifetime(subscription) { wait(for: [finished], timeout: 5) }
        return try XCTUnwrap(result).get()
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString,
            isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory
    }

    private func readWithoutKey(_ url: URL) throws -> String? {
        var configuration = Configuration()
        configuration.readonly = true
        let queue = try DatabaseQueue(path: url.path, configuration: configuration)
        return try queue.read { try String.fetchOne($0, sql: "SELECT value FROM secrets") }
    }
}

private final class TemporaryApplicationSupportFileManager: FileManager, @unchecked Sendable {
    private let applicationSupport: URL

    init(applicationSupport: URL) {
        self.applicationSupport = applicationSupport
        super.init()
    }

    override func url(for directory: SearchPathDirectory,
                      in domain: SearchPathDomainMask,
                      appropriateFor url: URL?,
                      create shouldCreate: Bool) throws -> URL {
        XCTAssertEqual(directory, .applicationSupportDirectory)
        XCTAssertEqual(domain, .userDomainMask)
        XCTAssertNil(url)
        XCTAssertTrue(shouldCreate)
        return applicationSupport
    }
}
