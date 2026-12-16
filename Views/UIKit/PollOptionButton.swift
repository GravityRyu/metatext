// Copyright © 2020 Metabolist. All rights reserved.

import Mastodon
import UIKit
import ViewModels

final class PollOptionButton: UIView {
    let button = UIButton()

    public var isSelected = false {
        didSet {
            imageView.image = isSelected ? selectedImage : image
            button.isSelected = isSelected
        }
    }

    private let label = AnimatedAttachmentLabel()
    private let imageView = UIImageView()
    private let image: UIImage?
    private let selectedImage: UIImage?

    // swiftlint:disable:next function_body_length
    init(title: String, emojis: [Emoji], multipleSelection: Bool, identityContext: IdentityContext) {
        image = PollSelectionMark.image(multipleSelection: multipleSelection, selected: false)
        selectedImage = PollSelectionMark.image(multipleSelection: multipleSelection, selected: true)

        super.init(frame: .zero)

        let stackView = UIStackView()

        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.spacing = .defaultSpacing
        stackView.alignment = .center

        stackView.addArrangedSubview(imageView)
        imageView.contentMode = .center
        imageView.setContentHuggingPriority(.required, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.required, for: .horizontal)

        stackView.addArrangedSubview(label)
        label.font = .preferredFont(forTextStyle: .callout)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0

        let attributedTitle = NSMutableAttributedString(string: title)

        attributedTitle.insert(emojis: emojis, view: label, identityContext: identityContext)
        attributedTitle.resizeAttachments(toLineHeight: label.font.lineHeight)

        label.attributedText = attributedTitle

        addSubview(button)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.accessibilityAttributedLabel = attributedTitle

        let touchStartAction = UIAction { [weak self] _ in self?.alpha = 0.75 }

        button.addAction(touchStartAction, for: .touchDown)
        button.addAction(touchStartAction, for: .touchDragEnter)

        let touchEndAction = UIAction { [weak self] _ in self?.alpha = 1 }

        button.addAction(touchEndAction, for: .touchDragExit)
        button.addAction(touchEndAction, for: .touchUpInside)
        button.addAction(touchEndAction, for: .touchUpOutside)
        button.addAction(touchEndAction, for: .touchCancel)

        let minimumHeight = heightAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension)
        minimumHeight.priority = .justBelowMax

        NSLayoutConstraint.activate([
            minimumHeight,
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor),
            button.leadingAnchor.constraint(equalTo: leadingAnchor),
            button.topAnchor.constraint(equalTo: topAnchor),
            button.trailingAnchor.constraint(equalTo: trailingAnchor),
            button.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension PollOptionButton {
    static func estimatedHeight(width: CGFloat, title: String) -> CGFloat {
        let titleWidth = max(1, width - PollSelectionMark.maximumWidth - .defaultSpacing)
        let titleHeight = title.height(width: titleWidth, font: .preferredFont(forTextStyle: .callout))
        return max(.minimumButtonDimension, titleHeight)
    }
}

enum PollSelectionMark {
    static let maximumWidth = max(
        image(multipleSelection: false, selected: false)?.size.width ?? 0,
        image(multipleSelection: false, selected: true)?.size.width ?? 0,
        image(multipleSelection: true, selected: false)?.size.width ?? 0,
        image(multipleSelection: true, selected: true)?.size.width ?? 0)

    static func image(multipleSelection: Bool, selected: Bool) -> UIImage? {
        let shape = multipleSelection ? "square" : "circle"
        return UIImage(systemName: selected ? "checkmark.\(shape)" : shape,
                       withConfiguration: UIImage.SymbolConfiguration(scale: .medium))
    }
}
