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
    private static let animatedContext: [SDWebImageContextOption: Any] = [
        .animatedImageClass: SDAnimatedImage.self
    ]
    private static let prefetcher: SDWebImagePrefetcher = {
        let prefetcher = SDWebImagePrefetcher()
        prefetcher.context = animatedContext
        return prefetcher
    }()
    private static let missingURLs: NSCache<NSURL, NSNumber> = {
        let cache = NSCache<NSURL, NSNumber>()
        cache.countLimit = 256
        return cache
    }()
    private static let recoveryCooldown: NSCache<NSURL, NSNumber> = {
        let cache = NSCache<NSURL, NSNumber>()
        cache.countLimit = 256
        return cache
    }()

    private(set) var loadedURL: URL?
    private var avatarRequest: Account.AvatarRequest?
    private var operation: SDWebImageCombinedOperation?
    private var loadID = UUID()
    private var retryableURLs = Set<URL>()
    private var recovery: Task<Void, Never>?
    private var attemptedRecovery = false

    deinit {
        operation?.cancel()
        recovery?.cancel()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        if window != nil {
            if attemptedRecovery {
                retryAfterCooldown()
            } else {
                scheduleRecovery()
            }
        } else {
            recovery?.cancel()
            recovery = nil
        }
    }

    static func prefetchURL(for request: Account.AvatarRequest) -> URL? {
        request.urls.first { !isKnownMissing($0) }
    }

    @discardableResult
    static func prefetch(_ urls: [URL], completed: SDWebImagePrefetcherCompletionBlock? = nil)
        -> SDWebImagePrefetchToken? {
        _ = registerAnimatedWebP
        return prefetcher.prefetchURLs(urls.filter { !isKnownMissing($0) }, progress: nil, completed: completed)
    }

    func setAvatar(_ request: Account.AvatarRequest?) {
        guard request != avatarRequest else {
            retryAfterCooldown()
            return
        }

        avatarRequest = request
        retryableURLs.removeAll()
        attemptedRecovery = false
        recovery?.cancel()
        recovery = nil
        loadID = UUID()
        operation?.cancel()
        operation = nil
        loadedURL = nil
        autoPlayAnimatedImage = request?.animates == true
        image = request == nil ? nil : UIImage(systemName: "person.crop.circle")

        guard let request, !request.urls.isEmpty else { return }

        _ = registerAnimatedWebP
        load(request.urls[...], animates: request.animates, isRetry: false, id: loadID)
    }

    private func load(_ urls: ArraySlice<URL>, animates: Bool, isRetry: Bool, id: UUID) {
        guard let index = urls.firstIndex(where: {
            !Self.isKnownMissing($0) && (!isRetry || !Self.isCoolingDown($0))
        }) else {
            scheduleRecovery()
            return
        }

        let url = urls[index]
        let manager = SDWebImageManager.shared
        var options: SDWebImageOptions = []
        if isRetry { options.insert(.retryFailed) }
        if animates, let cache = manager.imageCache as? SDImageCache,
           let cached = cache.imageFromMemoryCache(forKey: manager.cacheKey(for: url)),
           cached.sd_isAnimated, !(cached is SDAnimatedImage) {
            options.insert(.queryMemoryData)
        }

        // Share the original bytes between profiles, timelines and prefetch. In SDWebImage 5.13,
        // a coalesced first-frame decode can otherwise replace the original bytes in the disk cache.
        operation = manager.loadImage(
            with: url,
            options: options,
            context: Self.animatedContext,
            progress: nil) { [weak self] image, data, error, _, finished, _ in
            guard finished else { return }

            if animates, let image, image.sd_isAnimated, !(image is SDAnimatedImage), let data {
                // A legacy or non-avatar prefetch can have stored a UIKit animated image.
                DispatchQueue.global(qos: .userInitiated).async {
                    let animated = SDAnimatedImage(data: data, scale: image.scale) ?? image
                    DispatchQueue.main.async {
                        self?.display(image: animated, from: url, id: id)
                    }
                }
                return
            }

            DispatchQueue.main.async {
                guard let self, self.loadID == id else { return }

                self.operation = nil
                if let image {
                    self.display(image: animates ? image : Self.firstFrame(of: image), from: url, id: id)
                } else {
                    self.recordFailure(error, for: url, isRetry: isRetry)
                    self.load(urls[urls.index(after: index)...],
                              animates: animates,
                              isRetry: isRetry,
                              id: id)
                }
            }
        }
    }

    private func display(image: UIImage, from url: URL, id: UUID) {
        guard loadID == id else { return }

        operation = nil
        loadedURL = url
        self.image = image
    }

    private static func firstFrame(of image: UIImage) -> UIImage {
        if let firstFrame = image.images?.first { return firstFrame }

        if image is SDAnimatedImage, let cgImage = image.cgImage {
            return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        }

        return image
    }

    private func scheduleRecovery() {
        guard !attemptedRecovery, recovery == nil, operation == nil, loadedURL == nil, window != nil,
              !retryableURLs.isEmpty, let request = avatarRequest else { return }

        let id = loadID
        recovery = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, self.loadID == id else { return }

            self.recovery = nil
            guard let window = self.window, !self.isHidden, self.alpha > 0.01,
                  window.bounds.intersects(self.convert(self.bounds, to: window)) else { return }

            self.attemptedRecovery = true
            let urls = request.urls.filter { self.retryableURLs.contains($0) }
            self.load(urls[...], animates: request.animates, isRetry: true, id: id)
        }
    }

    private func retryAfterCooldown() {
        guard attemptedRecovery, recovery == nil, operation == nil, loadedURL == nil, window != nil,
              let request = avatarRequest else { return }

        let urls = request.urls.filter {
            retryableURLs.contains($0) && !Self.isKnownMissing($0) && !Self.isCoolingDown($0)
        }
        guard !urls.isEmpty else { return }

        load(urls[...], animates: request.animates, isRetry: true, id: loadID)
    }

    private static func isKnownMissing(_ url: URL) -> Bool {
        guard let deadline = missingURLs.object(forKey: url as NSURL) else { return false }

        return deadline.doubleValue > ProcessInfo.processInfo.systemUptime
    }

    private static func isCoolingDown(_ url: URL) -> Bool {
        guard let deadline = recoveryCooldown.object(forKey: url as NSURL) else { return false }

        return deadline.doubleValue > ProcessInfo.processInfo.systemUptime
    }

    private func recordFailure(_ error: Error?, for url: URL, isRetry: Bool) {
        if isRetry {
            Self.recoveryCooldown.setObject(NSNumber(value: ProcessInfo.processInfo.systemUptime + 30),
                                            forKey: url as NSURL)
        }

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
        } else if error.domain == SDWebImageErrorDomain {
            if error.code == SDWebImageError.blackListed.rawValue
                || error.code == SDWebImageError.badImageData.rawValue {
                retryableURLs.insert(url)
            }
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
