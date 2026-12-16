// Copyright © 2021 Metabolist. All rights reserved.

import Foundation
import SDWebImage
import ServiceLayer

struct ImageCacheConfiguration {
    private let environment: AppEnvironment

    init(environment: AppEnvironment) {
        self.environment = environment
    }
}

extension ImageCacheConfiguration {
    func configure() throws {
        SDImageCacheConfig.default.diskCacheClass = ImageDiskCache.self
        let cacheDirectory = try Self.sharedCachesDirectoryURL ?? FileManager.default.url(
            for: .cachesDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true)
        SDImageCache.defaultDiskCacheDirectory = cacheDirectory
            .appendingPathComponent("com.metabolist.metatext.images", isDirectory: true)
            .path
        ImageDiskCache.service = try ImageSerializationService(environment: environment)
        SDWebImageManager.shared.optionsProcessor = SDWebImageOptionsProcessor { _, options, context in
            var mutableOptions = options

            mutableOptions.insert(.retryFailed)
            mutableOptions.insert(.continueInBackground)

            return SDWebImageOptionsResult(options: options, context: context)
        }

        if let legacyImageCacheDirectoryURL = Self.legacyImageCacheDirectoryURL,
           FileManager.default.fileExists(atPath: legacyImageCacheDirectoryURL.path) {
            try? FileManager.default.removeItem(at: legacyImageCacheDirectoryURL)
        }
    }
}

private extension ImageCacheConfiguration {
    static let sharedCachesDirectoryURL = AppEnvironment.sharedContainerURL?
        .appendingPathComponent("Library")
        .appendingPathComponent("Caches")
    static let legacyImageCacheDirectoryURL =
        sharedCachesDirectoryURL?.appendingPathComponent("com.onevcat.Kingfisher.ImageCache.Images")
}
