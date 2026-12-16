// Copyright © 2021 Metabolist. All rights reserved.

import Foundation
import Mastodon
import SDWebImage
import ServiceLayer
import UIKit

struct ImageCacheConfiguration {
    private let environment: AppEnvironment

    init(environment: AppEnvironment) {
        self.environment = environment
    }
}

extension ImageCacheConfiguration {
    func configure() throws {
        _ = registerAnimatedWebP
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

// SDWebImage enables GIF/APNG by default. Its ImageIO WebP coder is opt-in.
private let registerAnimatedWebP: Void = {
    SDImageCodersManager.shared.addCoder(SDImageAWebPCoder.shared)
}()

final class AvatarImageView: SDAnimatedImageView {
    private static let missingURLs: NSCache<NSURL, NSNumber> = {
        let cache = NSCache<NSURL, NSNumber>()
        cache.countLimit = 256
        return cache
    }()

    private(set) var loadedURL: URL?
    private var avatarRequest: Account.AvatarRequest?
    private var operation: SDWebImageCombinedOperation?
    private var loadID = UUID()
    private var failedAt: TimeInterval?
    private var retryableURLs = Set<URL>()

    deinit { operation?.cancel() }

    static func prefetchURL(for request: Account.AvatarRequest) -> URL? {
        request.urls.first { !isKnownMissing($0) }
    }

    func setAvatar(_ request: Account.AvatarRequest?) {
        let isRetry = request == avatarRequest
        if isRetry {
            guard let failedAt,
                  ProcessInfo.processInfo.systemUptime - failedAt >= 15 else { return }
        }

        let urls = request?.urls.filter { !isRetry || retryableURLs.contains($0) } ?? []
        avatarRequest = request
        failedAt = nil
        retryableURLs.removeAll()
        loadID = UUID()
        operation?.cancel()
        operation = nil
        loadedURL = nil
        autoPlayAnimatedImage = request?.animates == true
        image = request == nil ? nil : UIImage(systemName: "person.crop.circle")

        guard let request, !urls.isEmpty else { return }

        _ = registerAnimatedWebP
        load(urls[...], animates: request.animates, isRetry: isRetry, id: loadID)
    }

    private func load(_ urls: ArraySlice<URL>, animates: Bool, isRetry: Bool, id: UUID) {
        guard let index = urls.firstIndex(where: { !Self.isKnownMissing($0) }) else {
            if !retryableURLs.isEmpty { failedAt = ProcessInfo.processInfo.systemUptime }
            return
        }

        let url = urls[index]
        var options: SDWebImageOptions = animates ? [] : .decodeFirstFrameOnly
        if isRetry { options.insert(.retryFailed) }
        // Persist the original bytes but keep a first-frame decode out of the shared memory cache.
        let context: [SDWebImageContextOption: Any] = animates
            ? [.animatedImageClass: SDAnimatedImage.self]
            : [.storeCacheType: SDImageCacheType.disk.rawValue]

        operation = SDWebImageManager.shared.loadImage(
            with: url, options: options, context: context, progress: nil) { [weak self] image, _, error, _, finished, _ in
                guard finished else { return }

                DispatchQueue.main.async {
                    guard let self, self.loadID == id else { return }

                    self.operation = nil
                    if let image {
                        self.image = image
                        self.loadedURL = url
                    } else {
                        self.recordFailure(error, for: url)
                        self.load(urls[urls.index(after: index)...],
                                  animates: animates, isRetry: isRetry, id: id)
                    }
                }
            }
    }

    private static func isKnownMissing(_ url: URL) -> Bool {
        guard let deadline = missingURLs.object(forKey: url as NSURL) else { return false }

        return deadline.doubleValue > ProcessInfo.processInfo.systemUptime
    }

    private func recordFailure(_ error: Error?, for url: URL) {
        guard let error = error as NSError? else { return }

        if let status = error.userInfo[SDWebImageErrorDownloadStatusCodeKey] as? Int {
            if status == 404 || status == 410 {
                Self.missingURLs.setObject(NSNumber(value: ProcessInfo.processInfo.systemUptime + 300),
                                          forKey: url as NSURL)
            } else if status == 408 || status == 429 || (500..<600).contains(status) {
                retryableURLs.insert(url)
            }
        } else if error.domain == NSURLErrorDomain {
            switch URLError.Code(rawValue: error.code) {
            case .notConnectedToInternet, .timedOut, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost,
                 .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
                retryableURLs.insert(url)
            default:
                break
            }
        } else if error.domain == SDWebImageErrorDomain, error.code == SDWebImageError.blackListed.rawValue {
            // Other SDWebImage clients can blacklist a URL before the avatar view sees its first error.
            retryableURLs.insert(url)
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
