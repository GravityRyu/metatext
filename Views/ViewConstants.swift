// Copyright © 2020 Metabolist. All rights reserved.

import SwiftUI

extension CGFloat {
    static let defaultSpacing: Self = 8
    static let compactSpacing: Self = 4
    static let ultraCompactSpacing: Self = 1
    static let defaultCornerRadius: Self = 8
    static let avatarDimension: Self = 50
    static let hairline = 1 / UIScreen.main.scale
    static let minimumButtonDimension: Self = 44
    static let barButtonItemDimension: Self = 28
    static let composeButtonDimension: Self = 48
    static let composeButtonSpacing: Self = defaultSpacing * 2
    static let defaultShadowRadius: Self = 2
    static let systemMenuWidth: Self = 250
    static let systemMenuInset: Self = 15
}

extension Float {
    static let defaultShadowOpacity: Self = 0.25
}

extension CGSize {
    static let blurHashSize = Self(width: 32, height: 32)
}

extension CGRect {
    static let defaultContentsRect = Self(origin: .zero, size: .init(width: 1, height: 1))
}

extension TimeInterval {
    static let defaultAnimationDuration: Self = 0.5
    static let shortAnimationDuration = defaultAnimationDuration / 2
    static let longAnimationDuration: Self = 1

    static func zeroIfReduceMotion(_ duration: Self) -> Self { UIAccessibility.isReduceMotionEnabled ? 0 : duration }
}

extension UIImage {
    static let highlightedButtonBackground = UIColor(white: 0, alpha: 0.5).image()
}

extension UIImage.SymbolConfiguration {
    static func inlineAction(compatibleWith traits: UITraitCollection,
                             weight: UIImage.SymbolWeight = .regular,
                             scale: UIImage.SymbolScale = .medium) -> Self {
        let pointSize = min(UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traits).pointSize, 18)
        return Self(pointSize: pointSize, weight: weight, scale: scale)
    }
}

extension UILayoutPriority {
    static let justBelowMax: Self = .init(999)
}

enum ContentCardStyle {
    static let insets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
    static let padding: CGFloat = 12
    static let margins = NSDirectionalEdgeInsets(top: insets.top + padding,
                                                 leading: insets.leading + padding,
                                                 bottom: insets.bottom + padding,
                                                 trailing: insets.trailing + padding)
    static let avatarDimension: CGFloat = 40
    static let cornerRadius: CGFloat = 17

    static let pageBackground = UIColor { traits in
        (traits.userInterfaceStyle == .dark ? UIColor.systemBackground : .systemGroupedBackground)
            .resolvedColor(with: traits)
    }

    static let background = UIColor { traits in
        (traits.userInterfaceStyle == .dark ? UIColor.secondarySystemBackground : .secondarySystemGroupedBackground)
            .resolvedColor(with: traits)
    }

    private static let selectedBackground = UIColor { traits in
        (traits.userInterfaceStyle == .dark ? UIColor.systemGray4 : .systemGray6).resolvedColor(with: traits)
    }

    static func configuration(for state: UICellConfigurationState) -> UIBackgroundConfiguration {
        var card = UIBackgroundConfiguration.clear()
        card.backgroundInsets = insets
        card.cornerRadius = cornerRadius
        card.backgroundColor = state.isHighlighted || state.isSelected ? selectedBackground : background
        card.strokeColor = .separator
        card.strokeWidth = 1 / max(1, state.traitCollection.displayScale)
        return card
    }

    static func installBackground(in view: UIView) {
        view.directionalLayoutMargins = margins
        guard !view.subviews.contains(where: { $0 is CardBackgroundView }) else { return }

        let card = CardBackgroundView()
        let guide = view.safeAreaLayoutGuide
        view.insertSubview(card, at: 0)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: guide.topAnchor, constant: insets.top),
            card.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: insets.leading),
            card.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -insets.bottom),
            card.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -insets.trailing)
        ])
    }

    private final class CardBackgroundView: UIView {
        init() {
            super.init(frame: .zero)

            translatesAutoresizingMaskIntoConstraints = false
            isUserInteractionEnabled = false
            backgroundColor = ContentCardStyle.background
            layer.cornerRadius = ContentCardStyle.cornerRadius
            layer.cornerCurve = .continuous
            updateStroke()

            registerForTraitChanges([UITraitUserInterfaceStyle.self,
                                     UITraitUserInterfaceLevel.self,
                                     UITraitDisplayScale.self,
                                     UITraitAccessibilityContrast.self]) { (view: CardBackgroundView, _) in
                view.updateStroke()
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        private func updateStroke() {
            layer.borderColor = UIColor.separator.resolvedColor(with: traitCollection).cgColor
            layer.borderWidth = 1 / max(1, traitCollection.displayScale)
        }
    }
}
