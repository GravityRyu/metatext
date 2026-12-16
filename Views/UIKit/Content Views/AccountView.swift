// Copyright © 2020 Metabolist. All rights reserved.

import Mastodon
import UIKit
import ViewModels

final class AccountView: UIView {
    let avatarImageView = AvatarImageView()
    let displayNameLabel = AnimatedAttachmentLabel()
    let accountLabel = UILabel()
    let noteTextView = TouchFallthroughTextView()
    let acceptFollowRequestButton = UIButton()
    let rejectFollowRequestButton = UIButton()
    let muteButton = UIButton(type: .system)
    let unmuteButton = UIButton(type: .system)
    let blockButton = UIButton(type: .system)
    let unblockButton = UIButton(type: .system)

    private let accountActionsStackView = UIStackView()
    private let noteDivider = UIView()
    private var accountConfiguration: AccountContentConfiguration

    init(configuration: AccountContentConfiguration) {
        self.accountConfiguration = configuration

        super.init(frame: .zero)

        initialSetup()
        applyAccountConfiguration()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension AccountView {
    static func estimatedHeight(width: CGFloat,
                                account: Account,
                                configuration: CollectionItem.AccountConfiguration) -> CGFloat {
        let margins = ContentCardStyle.margins
        let bodyWidth = max(1, width - margins.leading - margins.trailing)
        let actionsWidth: CGFloat
        switch configuration {
        case .followRequest:
            actionsWidth = .minimumButtonDimension * 2 + .compactSpacing + .defaultSpacing
        case .mute, .block:
            actionsWidth = bodyWidth / 3
        default:
            actionsWidth = 0
        }
        let nameWidth = max(1, bodyWidth - ContentCardStyle.avatarDimension - .defaultSpacing - actionsWidth)
        let nameHeight = account.displayName.height(width: nameWidth, font: .preferredFont(forTextStyle: .headline))
            + account.acct.height(width: nameWidth, font: .preferredFont(forTextStyle: .subheadline))
            + .compactSpacing
        let headerHeight = max(nameHeight, ContentCardStyle.avatarDimension)
        let minimumHeaderHeight: CGFloat = configuration == .followRequest ? .minimumButtonDimension : 0
        var height = margins.top + margins.bottom + max(headerHeight, minimumHeaderHeight)

        if configuration == .withNote && account.note.attributed.length > 0 {
            height += .defaultSpacing * 2 + .hairline + account.note.attributed.string.height(
                width: bodyWidth,
                font: .preferredFont(forTextStyle: .callout))
        }

        return height
    }
}

extension AccountView: UIContentView {
    var configuration: UIContentConfiguration {
        get { accountConfiguration }
        set {
            guard let accountConfiguration = newValue as? AccountContentConfiguration else { return }

            self.accountConfiguration = accountConfiguration

            applyAccountConfiguration()
        }
    }
}

private extension AccountView {
    // swiftlint:disable:next function_body_length
    func initialSetup() {
        let metadataStackView = UIStackView(arrangedSubviews: [displayNameLabel, accountLabel])
        metadataStackView.axis = .vertical
        metadataStackView.spacing = .compactSpacing

        let headerStackView = UIStackView(
            arrangedSubviews: [avatarImageView, metadataStackView, accountActionsStackView])
        headerStackView.alignment = .center
        headerStackView.spacing = .defaultSpacing

        let stackView = UIStackView(arrangedSubviews: [headerStackView, noteDivider, noteTextView])

        addSubview(stackView)
        directionalLayoutMargins = ContentCardStyle.margins
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical
        stackView.spacing = .defaultSpacing

        avatarImageView.layer.cornerRadius = ContentCardStyle.avatarDimension / 2
        avatarImageView.clipsToBounds = true

        displayNameLabel.numberOfLines = 0
        displayNameLabel.lineBreakMode = .byWordWrapping
        displayNameLabel.font = .preferredFont(forTextStyle: .headline)
        displayNameLabel.adjustsFontForContentSizeCategory = true
        accountLabel.numberOfLines = 0
        accountLabel.lineBreakMode = .byCharWrapping
        accountLabel.font = .preferredFont(forTextStyle: .subheadline)
        accountLabel.adjustsFontForContentSizeCategory = true
        accountLabel.textColor = .secondaryLabel
        noteDivider.backgroundColor = .separator
        noteTextView.backgroundColor = .clear
        noteTextView.onLinkSelected = { [weak self] url in
            self?.accountConfiguration.viewModel.urlSelected(url)
        }

        accountActionsStackView.spacing = .compactSpacing
        accountActionsStackView.alignment = .center

        accountActionsStackView.addArrangedSubview(acceptFollowRequestButton)
        acceptFollowRequestButton.setImage(UIImage(systemName: "checkmark.circle"), for: .normal)
        acceptFollowRequestButton.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        acceptFollowRequestButton.addAction(
            UIAction { [weak self] _ in self?.accountConfiguration.viewModel.acceptFollowRequest() },
            for: .touchUpInside)

        accountActionsStackView.addArrangedSubview(rejectFollowRequestButton)
        rejectFollowRequestButton.setImage(UIImage(systemName: "xmark.circle"), for: .normal)
        rejectFollowRequestButton.tintColor = .systemRed
        rejectFollowRequestButton.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        rejectFollowRequestButton.addAction(
            UIAction { [weak self] _ in self?.accountConfiguration.viewModel.rejectFollowRequest() },
            for: .touchUpInside)

        accountActionsStackView.addArrangedSubview(muteButton)
        muteButton.setTitle(NSLocalizedString("account.mute", comment: ""), for: .normal)
        muteButton.titleLabel?.adjustsFontForContentSizeCategory = true
        muteButton.titleLabel?.font = .preferredFont(forTextStyle: .callout)
        muteButton.addAction(
            UIAction { [weak self] _ in self?.accountConfiguration.viewModel.confirmMute() },
            for: .touchUpInside)
        muteButton.isHidden = true

        accountActionsStackView.addArrangedSubview(unmuteButton)
        unmuteButton.setTitle(NSLocalizedString("account.unmute", comment: ""), for: .normal)
        unmuteButton.titleLabel?.adjustsFontForContentSizeCategory = true
        unmuteButton.titleLabel?.font = .preferredFont(forTextStyle: .callout)
        unmuteButton.addAction(
            UIAction { [weak self] _ in self?.accountConfiguration.viewModel.confirmUnmute() },
            for: .touchUpInside)
        unmuteButton.isHidden = true

        accountActionsStackView.addArrangedSubview(blockButton)
        blockButton.setTitle(NSLocalizedString("account.block", comment: ""), for: .normal)
        blockButton.titleLabel?.adjustsFontForContentSizeCategory = true
        blockButton.titleLabel?.font = .preferredFont(forTextStyle: .callout)
        blockButton.addAction(
            UIAction { [weak self] _ in self?.accountConfiguration.viewModel.confirmBlock() },
            for: .touchUpInside)
        blockButton.isHidden = true

        accountActionsStackView.addArrangedSubview(unblockButton)
        unblockButton.setTitle(NSLocalizedString("account.unblock", comment: ""), for: .normal)
        unblockButton.titleLabel?.adjustsFontForContentSizeCategory = true
        unblockButton.titleLabel?.font = .preferredFont(forTextStyle: .callout)
        unblockButton.addAction(
            UIAction { [weak self] _ in self?.accountConfiguration.viewModel.confirmUnblock() },
            for: .touchUpInside)
        unblockButton.isHidden = true

        let dividerHeight = noteDivider.heightAnchor.constraint(equalToConstant: .hairline)
        dividerHeight.priority = .justBelowMax
        let actionWidth = accountActionsStackView.widthAnchor.constraint(
            lessThanOrEqualTo: headerStackView.widthAnchor, multiplier: 0.5)
        actionWidth.priority = .defaultHigh

        for case let button as UIButton in accountActionsStackView.arrangedSubviews {
            button.titleLabel?.numberOfLines = 0
            button.titleLabel?.lineBreakMode = .byWordWrapping
            let height = button.heightAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension)
            let width = button.widthAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension)
            height.priority = .justBelowMax
            width.priority = .justBelowMax
            NSLayoutConstraint.activate([height, width])
        }

        NSLayoutConstraint.activate([
            avatarImageView.widthAnchor.constraint(equalToConstant: ContentCardStyle.avatarDimension),
            avatarImageView.heightAnchor.constraint(equalTo: avatarImageView.widthAnchor),
            dividerHeight,
            actionWidth,
            stackView.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            stackView.topAnchor.constraint(equalTo: layoutMarginsGuide.topAnchor),
            stackView.bottomAnchor.constraint(equalTo: layoutMarginsGuide.bottomAnchor),
            stackView.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor)
        ])

        isAccessibilityElement = true
        updateRequestSymbols()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in
            view.updateRequestSymbols()
            view.applyAccountConfiguration()
        }
    }

    func updateRequestSymbols() {
        let configuration = UIImage.SymbolConfiguration.inlineAction(compatibleWith: traitCollection)
        acceptFollowRequestButton.setPreferredSymbolConfiguration(configuration, forImageIn: .normal)
        rejectFollowRequestButton.setPreferredSymbolConfiguration(configuration, forImageIn: .normal)
    }

    // swiftlint:disable:next function_body_length
    func applyAccountConfiguration() {
        let viewModel = accountConfiguration.viewModel

        avatarImageView.setAvatar(viewModel.avatarRequest())

        let mutableDisplayName = NSMutableAttributedString(string: viewModel.displayName)

        mutableDisplayName.insert(emojis: viewModel.emojis,
                                  view: displayNameLabel,
                                  identityContext: viewModel.identityContext)
        mutableDisplayName.resizeAttachments(toLineHeight: displayNameLabel.font.lineHeight)
        displayNameLabel.attributedText = mutableDisplayName

        displayNameLabel.isHidden = viewModel.displayName.isEmpty

        accountLabel.text = viewModel.accountName

        if viewModel.configuration == .withNote && viewModel.note.length > 0 {
            let noteFont = UIFont.preferredFont(forTextStyle: .callout, compatibleWith: traitCollection)
            let mutableNote = NSMutableAttributedString(attributedString: viewModel.note)
            let noteRange = NSRange(location: 0, length: mutableNote.length)

            mutableNote.removeAttribute(.font, range: noteRange)
            mutableNote.addAttributes(
                [.font: noteFont as Any,
                 .foregroundColor: UIColor.label],
                range: noteRange)
            mutableNote.insert(emojis: viewModel.emojis, view: noteTextView, identityContext: viewModel.identityContext)
            mutableNote.resizeAttachments(toLineHeight: noteFont.lineHeight)

            noteTextView.attributedText = mutableNote
            noteTextView.isHidden = false
        } else {
            noteTextView.isHidden = true
        }
        noteDivider.isHidden = noteTextView.isHidden

        let isFollowRequest = viewModel.configuration == .followRequest

        acceptFollowRequestButton.isHidden = !isFollowRequest
        rejectFollowRequestButton.isHidden = !isFollowRequest

        let canMute = viewModel.configuration == .mute
        let canBlock = viewModel.configuration == .block
        muteButton.isHidden = !canMute || viewModel.relationship?.muting != false
        unmuteButton.isHidden = !canMute || viewModel.relationship?.muting != true
        blockButton.isHidden = !canBlock || viewModel.relationship?.blocking != false
        unblockButton.isHidden = !canBlock || viewModel.relationship?.blocking != true
        accountActionsStackView.isHidden = accountActionsStackView.arrangedSubviews.allSatisfy(\.isHidden)

        let accessibilityAttributedLabel = NSMutableAttributedString(string: "")

        if !displayNameLabel.isHidden, let displayName = displayNameLabel.attributedText {
            accessibilityAttributedLabel.append(displayName)
            accessibilityAttributedLabel.appendWithSeparator(viewModel.accountName)
        } else {
            accessibilityAttributedLabel.appendWithSeparator(viewModel.accountName)
        }

        if !noteTextView.isHidden, let note = noteTextView.attributedText {
            accessibilityAttributedLabel.appendWithSeparator(note)
        }

        self.accessibilityAttributedLabel = accessibilityAttributedLabel

        if isFollowRequest {
            accessibilityCustomActions = [
                UIAccessibilityCustomAction(
                    name: NSLocalizedString(
                        "account.accept-follow-request-button.accessibility-label",
                        comment: "")) { [weak self] _ in
                        self?.accountConfiguration.viewModel.acceptFollowRequest()

                        return true
                    },
                UIAccessibilityCustomAction(
                    name: NSLocalizedString(
                        "account.reject-follow-request-button.accessibility-label",
                        comment: "")) { [weak self] _ in
                        self?.accountConfiguration.viewModel.rejectFollowRequest()

                        return true
                    }]
        } else if viewModel.configuration == .mute, let relationship = viewModel.relationship {
            if relationship.muting {
                accessibilityCustomActions = [
                    UIAccessibilityCustomAction(
                        name: NSLocalizedString(
                            "account.unmute",
                            comment: "")) { [weak self] _ in
                            self?.accountConfiguration.viewModel.confirmUnmute()

                            return true
                        }]
            } else {
                accessibilityCustomActions = [
                    UIAccessibilityCustomAction(
                        name: NSLocalizedString(
                            "account.mute",
                            comment: "")) { [weak self] _ in
                            self?.accountConfiguration.viewModel.confirmMute()

                            return true
                        }]
            }
        } else if viewModel.configuration == .block, let relationship = viewModel.relationship {
            if relationship.blocking {
                accessibilityCustomActions = [
                    UIAccessibilityCustomAction(
                        name: NSLocalizedString(
                            "account.unblock",
                            comment: "")) { [weak self] _ in
                            self?.accountConfiguration.viewModel.confirmUnblock()

                            return true
                        }]
            } else {
                accessibilityCustomActions = [
                    UIAccessibilityCustomAction(
                        name: NSLocalizedString(
                            "account.block",
                            comment: "")) { [weak self] _ in
                            self?.accountConfiguration.viewModel.confirmBlock()

                            return true
                        }]
            }
        } else {
            accessibilityCustomActions = []
        }
    }
}

enum AccountModerationActions {
    static func muteAndBlock(for account: AccountViewModel, relationship: Relationship?) -> [UIAction] {
        guard let relationship else { return [] }

        let toggleMute = relationship.muting ? account.confirmUnmute : account.confirmMute
        let toggleBlock = relationship.blocking ? account.confirmUnblock : account.confirmBlock

        return [
            UIAction(
                title: relationship.muting
                    ? NSLocalizedString("account.unmute", comment: "")
                    : NSLocalizedString("account.mute", comment: ""),
                image: UIImage(systemName: relationship.muting ? "speaker" : "speaker.slash")) { _ in toggleMute() },
            UIAction(
                title: relationship.blocking
                    ? NSLocalizedString("account.unblock", comment: "")
                    : NSLocalizedString("account.block", comment: ""),
                image: UIImage(systemName: "slash.circle"),
                attributes: .destructive) { _ in toggleBlock() }
        ]
    }

    static func domainBlock(for account: AccountViewModel, relationship: Relationship?) -> UIAction? {
        guard let relationship, !account.isLocal, let domain = account.domain else { return nil }

        let title = relationship.domainBlocking
            ? NSLocalizedString("account.domain-unblock-%@", comment: "")
            : NSLocalizedString("account.domain-block-%@", comment: "")
        let toggle = relationship.domainBlocking ? account.confirmDomainUnblock : account.confirmDomainBlock

        return UIAction(
            title: String.localizedStringWithFormat(title, domain),
            image: UIImage(systemName: "slash.circle"),
            attributes: .destructive) { _ in toggle(domain) }
    }
}
