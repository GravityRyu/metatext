// Copyright © 2020 Metabolist. All rights reserved.

import Combine
import Mastodon
import UIKit
import ViewModels

final class StatusBodyView: UIView {
    let spoilerTextLabel = AnimatedAttachmentLabel()
    let toggleShowContentButton = UIButton.prominentCapsule()
    let contentTextView = TouchFallthroughTextView()
    let attachmentsView = AttachmentsView()
    let pollView = PollView()
    let cardView = CardView()
    private var emojiUpdates: AnyCancellable?

    var viewModel: StatusViewModel? {
        didSet {
            emojiUpdates = nil
            guard let viewModel = viewModel else { return }

            let isContextParent = viewModel.configuration.isContextParent
            contentTextView.shouldFallthrough = !isContextParent

            renderText(viewModel: viewModel, emojis: viewModel.contentEmojis)
            contentTextView.isHidden = viewModel.content.length == 0 || !viewModel.shouldShowContent
            spoilerTextLabel.isHidden = viewModel.spoilerText.isEmpty
            toggleShowContentButton.setTitle(
                viewModel.shouldShowContent
                    ? NSLocalizedString("status.show-less", comment: "")
                    : NSLocalizedString("status.show-more", comment: ""),
                for: .normal)
            toggleShowContentButton.isHidden = viewModel.spoilerText.isEmpty

            attachmentsView.isHidden = viewModel.attachmentViewModels.isEmpty
            attachmentsView.viewModel = viewModel

            pollView.isHidden = viewModel.pollOptions.isEmpty || !viewModel.shouldShowContent
            pollView.viewModel = viewModel
            pollView.isAccessibilityElement = !isContextParent || viewModel.hasVotedInPoll || viewModel.isPollExpired

            cardView.viewModel = viewModel.cardViewModel
            cardView.isHidden = viewModel.cardViewModel == nil || !viewModel.shouldShowContent

            accessibilityAttributedLabel = accessibilityAttributedLabel(forceShowContent: false)

            var accessibilityCustomActions = [UIAccessibilityCustomAction]()

            viewModel.content.enumerateAttribute(
                .link,
                in: NSRange(location: 0, length: viewModel.content.length),
                options: []) { attribute, range, _ in
                guard let url = attribute as? URL else { return }

                accessibilityCustomActions.append(
                    UIAccessibilityCustomAction(
                        name: String.localizedStringWithFormat(
                            NSLocalizedString("accessibility.activate-link-%@", comment: ""),
                            viewModel.content.attributedSubstring(from: range).string)) { [weak self] _ in
                        self?.contentTextView.activateLink(url) ?? false
                    })
            }

            self.accessibilityCustomActions =
                accessibilityCustomActions + attachmentsView.attachmentViewAccessibilityCustomActions

            emojiUpdates = viewModel.contentEmojiUpdates
                .receive(on: DispatchQueue.main)
                .sink { [weak self, weak viewModel] emojis in
                    guard let self, let viewModel, self.viewModel === viewModel else { return }
                    self.renderText(viewModel: viewModel, emojis: emojis)
                    self.accessibilityAttributedLabel = self.accessibilityAttributedLabel(forceShowContent: false)
                }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        initialSetup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension StatusBodyView {
    static func estimatedHeight(width: CGFloat,
                                identityContext: IdentityContext,
                                status: Status,
                                configuration: CollectionItem.StatusConfiguration) -> CGFloat {
        let contentFont = UIFont.preferredFont(forTextStyle: configuration.isContextParent ? .title3 : .callout)
        var height: CGFloat = 0

        var contentHeight = status.displayStatus.content.attributed.string.height(
            width: width,
            font: contentFont)

        if status.displayStatus.card != nil {
            contentHeight += .compactSpacing
            contentHeight += CardView.estimatedHeight(
                width: width,
                identityContext: identityContext,
                status: status,
                configuration: configuration)
        }

        if status.displayStatus.poll != nil {
            contentHeight += .defaultSpacing
            contentHeight += PollView.estimatedHeight(
                width: width,
                identityContext: identityContext,
                status: status,
                configuration: configuration)
        }

        if status.displayStatus.spoilerText.isEmpty {
            height += contentHeight
        } else {
            height += status.displayStatus.spoilerText.height(width: width, font: contentFont)
            height += .compactSpacing
            height += NSLocalizedString("status.show-more", comment: "").height(
                width: width,
                font: .preferredFont(forTextStyle: .headline))

            if configuration.showContentToggled != identityContext.identity.preferences.readingExpandSpoilers {
                height += .compactSpacing
                height += contentHeight
            }
        }

        if !status.displayStatus.mediaAttachments.isEmpty {
            height += .compactSpacing
            height += AttachmentsView.estimatedHeight(
                width: width,
                identityContext: identityContext,
                status: status,
                configuration: configuration)
        }

        return height
    }

    func accessibilityAttributedLabel(forceShowContent: Bool) -> NSAttributedString {
        let accessibilityAttributedLabel = NSMutableAttributedString(string: "")

        if !spoilerTextLabel.isHidden,
           let spoilerText = spoilerTextLabel.attributedText,
           let viewModel = viewModel,
           !viewModel.shouldShowContent,
           !forceShowContent {
            accessibilityAttributedLabel.appendWithSeparator(
                NSLocalizedString("status.content-warning.accessibility", comment: ""))

            accessibilityAttributedLabel.appendWithSeparator(spoilerText)
        } else if (!contentTextView.isHidden || forceShowContent), let content = contentTextView.attributedText {
            accessibilityAttributedLabel.append(content)
        }

        for view in [attachmentsView, pollView, cardView] where !view.isHidden {
            guard let viewAccessibilityLabel = view.accessibilityLabel else { continue }

            accessibilityAttributedLabel.appendWithSeparator(viewAccessibilityLabel)
        }

        return accessibilityAttributedLabel
    }
}

private extension StatusBodyView {
    func renderText(viewModel: StatusViewModel, emojis: [Emoji]) {
        let content = NSMutableAttributedString(attributedString: viewModel.content)
        let spoiler = NSMutableAttributedString(string: viewModel.spoilerText)
        content.insert(emojis: emojis, view: contentTextView, identityContext: viewModel.identityContext)
        spoiler.insert(emojis: emojis, view: spoilerTextLabel, identityContext: viewModel.identityContext)
        applyTextAppearance(content: content, spoiler: spoiler)
    }

    func applyTextAppearance(content: NSMutableAttributedString, spoiler: NSMutableAttributedString) {
        let isContextParent = viewModel?.configuration.isContextParent == true
        let font = UIFont.preferredFont(forTextStyle: isContextParent ? .title3 : .callout,
                                        compatibleWith: traitCollection)
        content.addAttributes([.font: font, .foregroundColor: UIColor.label],
                              range: NSRange(location: 0, length: content.length))
        content.resizeAttachments(toLineHeight: font.lineHeight)
        contentTextView.attributedText = content

        spoiler.resizeAttachments(toLineHeight: font.lineHeight)
        spoilerTextLabel.font = font
        spoilerTextLabel.attributedText = spoiler
    }

    func initialSetup() {
        let stackView = UIStackView()

        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical
        stackView.spacing = .defaultSpacing

        spoilerTextLabel.numberOfLines = 0
        spoilerTextLabel.adjustsFontForContentSizeCategory = true
        stackView.addArrangedSubview(spoilerTextLabel)

        toggleShowContentButton.addAction(
            UIAction { [weak self] _ in self?.viewModel?.toggleShowContent() },
            for: .touchUpInside)
        stackView.addArrangedSubview(toggleShowContentButton)

        contentTextView.adjustsFontForContentSizeCategory = true
        contentTextView.backgroundColor = .clear
        contentTextView.contentInsetAdjustmentBehavior = .never
        contentTextView.textContainer.widthTracksTextView = true
        contentTextView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        contentTextView.onLinkSelected = { [weak self] url in
            self?.viewModel?.urlSelected(url)
        }
        stackView.addArrangedSubview(contentTextView)

        stackView.addArrangedSubview(attachmentsView)

        stackView.addArrangedSubview(pollView)

        cardView.button.addAction(
            UIAction { [weak self] _ in
                guard
                    let viewModel = self?.viewModel,
                    let url = viewModel.cardViewModel?.url
                else { return }

                viewModel.urlSelected(url)
            },
            for: .touchUpInside)
        stackView.addArrangedSubview(cardView)

        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in
            guard let content = view.contentTextView.attributedText,
                  let spoiler = view.spoilerTextLabel.attributedText else { return }

            view.applyTextAppearance(content: NSMutableAttributedString(attributedString: content),
                                     spoiler: NSMutableAttributedString(attributedString: spoiler))
        }
    }
}
