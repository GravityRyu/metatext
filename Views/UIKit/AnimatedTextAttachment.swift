// Copyright © 2021 Metabolist. All rights reserved.

import SDWebImage
import UIKit

final class AnimatedTextAttachment: NSTextAttachment {
    let token: String

    private weak var owner: (UIView & EmojiInsertable)?
    private weak var animationLayoutManager: AnimatingLayoutManager?
    private var characterIndex: Int?
    private var request: SDWebImageCombinedOperation?
    private var player: SDAnimatedImagePlayer?
    private var currentFrame: UIImage?
    private var startedAnimating = false

    init(token: String, owner: UIView & EmojiInsertable) {
        self.token = token
        self.owner = owner
        super.init(data: nil, ofType: nil)
        accessibilityLabel = token
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        request?.cancel()
        player?.stopPlaying()
    }

    func load(primaryURL: URL, fallbackURL: URL, animate: Bool) {
        load(url: primaryURL, fallbackURL: primaryURL == fallbackURL ? nil : fallbackURL, animate: animate)
    }

    override func image(forBounds imageBounds: CGRect,
                        textContainer: NSTextContainer?,
                        characterIndex charIndex: Int) -> UIImage? {
        animationLayoutManager = textContainer?.layoutManager as? AnimatingLayoutManager
        characterIndex = charIndex

        if !startedAnimating, player != nil, ownerIsVisible {
            startedAnimating = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard self.ownerIsVisible else {
                    self.startedAnimating = false
                    return
                }
                self.player?.startPlaying()
            }
        }

        return currentFrame ?? image
    }
}

private extension AnimatedTextAttachment {
    var ownerIsVisible: Bool {
        guard let owner,
              let window = owner.window,
              let text = owner.emojiAttributedText,
              let characterIndex,
              characterIndex >= 0,
              characterIndex < text.length,
              let activeAttachment = text.attribute(
                .attachment, at: characterIndex, effectiveRange: nil) as? AnimatedTextAttachment,
              activeAttachment === self,
              owner.convert(owner.bounds, to: window).intersects(window.bounds)
        else { return false }

        var view: UIView? = owner
        while let current = view {
            guard !current.isHidden, current.alpha > 0.01 else { return false }
            view = current.superview
        }

        return true
    }

    func load(url: URL, fallbackURL: URL?, animate: Bool) {
        let options: SDWebImageOptions = animate ? [] : .decodeFirstFrameOnly
        let context: [SDWebImageContextOption: Any]? = animate ? [.animatedImageClass: SDAnimatedImage.self] : nil

        request = SDWebImageManager.shared.loadImage(
            with: url,
            options: options,
            context: context,
            progress: nil) { [weak self] image, _, _, _, finished, _ in
            guard finished else { return }

            // A cache hit can finish before the caller assigns the attributed string to the view.
            DispatchQueue.main.async {
                guard let self else { return }
                self.request = nil

                if let image {
                    self.setLoadedImage(image, animate: animate)
                } else if let fallbackURL {
                    self.load(url: fallbackURL, fallbackURL: nil, animate: animate)
                } else {
                    self.owner?.restoreToken(for: self)
                }
            }
        }
    }

    func setLoadedImage(_ loadedImage: UIImage, animate: Bool) {
        image = Self.squareImage(loadedImage)

        if animate, let animated = loadedImage as? SDAnimatedImage, animated.animatedImageFrameCount > 1 {
            player = SDAnimatedImagePlayer(provider: animated)
            player?.animationFrameHandler = { [weak self] _, frame in
                guard let self else { return }

                guard self.ownerIsVisible else {
                    self.player?.pausePlaying()
                    self.startedAnimating = false
                    return
                }

                self.currentFrame = Self.squareImage(frame)
                self.redraw()
            }
        }

        redraw()
    }

    func redraw() {
        if let characterIndex {
            animationLayoutManager?.redraw(self, at: characterIndex)
        }
        owner?.setNeedsDisplay()
    }

    static func squareImage(_ image: UIImage) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0, size.width != size.height else { return image }

        let side = min(256, max(size.width, size.height) * image.scale)
        let ratio = side / max(size.width, size.height)
        let width = size.width * ratio
        let height = size.height * ratio
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1

        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side - width) / 2, y: (side - height) / 2, width: width, height: height))
        }
    }
}
