// Copyright © 2020 Metabolist. All rights reserved.

import Foundation

extension FileManager {
    enum DatabaseDirectoryError: Error {
        case containerURLNotFound
        case unexpectedFileExistsWithDBDirectoryName
    }

    func appGroupContainerURL(_ appGroup: String) throws -> URL {
        guard let containerURL = containerURL(forSecurityApplicationGroupIdentifier: appGroup) else {
            throw DatabaseDirectoryError.containerURLNotFound
        }

        return containerURL
    }

    func databaseDirectoryURL(name: String, sharedContainerURL: URL?) throws -> URL {
        let containerURL = try sharedContainerURL ?? url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true)
        let databaseDirectoryURL = containerURL.appendingPathComponent("DB", isDirectory: true)
        var isDirectory: ObjCBool = false

        if !fileExists(atPath: databaseDirectoryURL.path, isDirectory: &isDirectory) {
            try createDirectory(at: databaseDirectoryURL,
                                withIntermediateDirectories: true,
                                attributes: [.protectionKey: FileProtectionType.completeUnlessOpen])
        } else if !isDirectory.boolValue {
            throw DatabaseDirectoryError.unexpectedFileExistsWithDBDirectoryName
        }

        return databaseDirectoryURL.appendingPathComponent(name)
    }
}
