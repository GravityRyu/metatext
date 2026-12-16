// Copyright © 2020 Metabolist. All rights reserved.

import Combine
import Mastodon
import UIKit
import ViewModels

final class StatusBodyView: UIView {
    private static let spoilerButtonInsets = NSDirectionalEdgeInsets(
        top: .defaultSpacing,
        leading: .defaultSpacing * 2,
        bottom: .defaultSpacing,
        trailing: .defaultSpacing * 2)

    let spoilerTextLabel = AnimatedAttachmentLabel()
    let toggleShowContentButton: UIButton = {
        var configuration = UIButton.Configuration.tinted()
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = .secondarySystemFill
        configuration.baseForegroundColor = .label
        configuration.contentInsets = StatusBodyView.spoilerButtonInsets
        configuration.titleLineBreakMode = .byWordWrapping
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .preferredFont(forTextStyle: .headline)
            attributes.foregroundColor = .label
            return attributes
        }

        let button = UIButton(configuration: configuration)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        return button
    }()
    let contentTextView = TouchFallthroughTextView()
    let attachmentsView = AttachmentsView()
    let pollView = PollView()
    let cardView = CardView()
    private let stackView = UIStackView()
    private var previewWarning: UIStackView?
    private var emojiUpdates: AnyCancellable?

    var isReadOnlyPreview = false {
        didSet { updateSpoilerPresentation() }
    }

    var viewModel: StatusViewModel? {
        didSet {
            emojiUpdates = nil
            updateSpoilerPresentation()
            guard let viewModel = viewModel else {
                accessibilityAttributedLabel = nil
                accessibilityCustomActions = nil
                return
            }

            let isContextParent = viewModel.configuration.isContextParent
            contentTextView.shouldFallthrough = !isContextParent

            renderText(viewModel: viewModel, emojis: viewModel.contentEmojis)
            contentTextView.isHidden = viewModel.content.length == 0 || !viewModel.shouldShowContent
            spoilerTextLabel.isHidden = viewModel.spoilerText.isEmpty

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

    var hasPreviewContent: Bool {
        let sections: [UIView] = [spoilerTextLabel, toggleShowContentButton, contentTextView,
                                  attachmentsView, pollView, cardView]
        return viewModel != nil && (previewWarning?.isHidden == false || sections.contains { !$0.isHidden })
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
                                configuration: CollectionItem.StatusConfiguration,
                                isReadOnlyPreview: Bool = false) -> CGFloat {
        let contentFont = UIFont.preferredFont(forTextStyle: configuration.isContextParent ? .title3 : .callout)
        var height: CGFloat = 0

        let contentHeight = estimatedContentHeight(width: width,
                                                   identityContext: identityContext,
                                                   status: status,
                                                   configuration: configuration,
                                                   font: contentFont)

        if status.displayStatus.spoilerText.isEmpty {
            height += contentHeight
        } else {
            let showsContent = configuration.showContentToggled
                != identityContext.identity.preferences.readingExpandSpoilers
            height += status.displayStatus.spoilerText.height(width: width, font: contentFont)

            if isReadOnlyPreview {
                if !showsContent {
                    let font = UIFont.preferredFont(forTextStyle: .footnote)
                    height += .defaultSpacing + Self.contentWarningTitle.height(
                        width: max(1, width - font.pointSize - .compactSpacing), font: font)
                }
            } else {
                let buttonInsets = Self.spoilerButtonInsets
                let titleHeight = Self.spoilerButtonTitle(showsContent: showsContent).height(
                    width: max(1, width - buttonInsets.leading - buttonInsets.trailing),
                    font: .preferredFont(forTextStyle: .headline))
                height += .defaultSpacing
                    + max(.minimumButtonDimension, titleHeight + buttonInsets.top + buttonInsets.bottom)
            }

            if showsContent {
                height += .defaultSpacing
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
            accessibilityAttributedLabel.append(NSAttributedString(string: Self.contentWarningTitle))
            accessibilityAttributedLabel.appendWithSeparator(spoilerText)
        } else if !contentTextView.isHidden || forceShowContent, let content = contentTextView.attributedText {
            accessibilityAttributedLabel.append(content)
        }

        for view in [attachmentsView, pollView, cardView] where !view.isHidden {
            guard let viewAccessibilityLabel = view.accessibilityLabel,
                  !viewAccessibilityLabel.isEmpty
            else { continue }

            if accessibilityAttributedLabel.length == 0 {
                accessibilityAttributedLabel.append(NSAttributedString(string: viewAccessibilityLabel))
            } else {
                accessibilityAttributedLabel.appendWithSeparator(viewAccessibilityLabel)
            }
        }

        return accessibilityAttributedLabel
    }
}

private extension StatusBodyView {
    static func estimatedContentHeight(width: CGFloat,
                                       identityContext: IdentityContext,
                                       status: Status,
                                       configuration: CollectionItem.StatusConfiguration,
                                       font: UIFont) -> CGFloat {
        var contentHeight = status.displayStatus.content.attributed.string.height(
            width: width,
            font: font)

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

        return contentHeight
    }

    static var contentWarningTitle: String {
        NSLocalizedString("status.content-warning.accessibility", comment: "")
    }

    static func spoilerButtonTitle(showsContent: Bool) -> String {
        showsContent ? NSLocalizedString("status.show-less", comment: "")
            : NSLocalizedString("status.show-more", comment: "")
    }

    func updateSpoilerPresentation() {
        let hasWarning = viewModel?.spoilerText.isEmpty == false
        let showsContent = viewModel?.shouldShowContent == true
        let showsPreviewWarning = hasWarning && isReadOnlyPreview && !showsContent
        toggleShowContentButton.isHidden = !hasWarning || isReadOnlyPreview
        if showsPreviewWarning, previewWarning == nil {
            let warning = makePreviewWarning()
            stackView.insertArrangedSubview(warning, at: 2)
            previewWarning = warning
        }
        previewWarning?.isHidden = !showsPreviewWarning
        toggleShowContentButton.configuration?.title = Self.spoilerButtonTitle(showsContent: showsContent)
    }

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

    func makePreviewWarning() -> UIStackView {
        let previewIcon = UIImageView(image: UIImage(
            systemName: "eye.slash",
            withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote)))
        previewIcon.tintColor = .secondaryLabel
        previewIcon.setContentHuggingPriority(.required, for: .horizontal)
        previewIcon.setContentCompressionResistancePriority(.required, for: .horizontal)

        let previewLabel = UILabel()
        previewLabel.text = Self.contentWarningTitle
        previewLabel.font = .preferredFont(forTextStyle: .footnote)
        previewLabel.adjustsFontForContentSizeCategory = true
        previewLabel.textColor = .secondaryLabel
        previewLabel.numberOfLines = 0

        let warning = UIStackView(arrangedSubviews: [previewIcon, previewLabel])
        warning.alignment = .top
        warning.spacing = .compactSpacing
        warning.accessibilityElementsHidden = true
        warning.isUserInteractionEnabled = false
        return warning
    }

    func initialSetup() {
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
        let minimumSpoilerButtonHeight = toggleShowContentButton.heightAnchor.constraint(
            greaterThanOrEqualToConstant: .minimumButtonDimension)
        minimumSpoilerButtonHeight.priority = .justBelowMax
        minimumSpoilerButtonHeight.isActive = true
        updateSpoilerPresentation()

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
