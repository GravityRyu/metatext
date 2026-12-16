// Copyright © 2020 Metabolist. All rights reserved.

import UIKit
import ViewModels

extension AccountHeaderView {
    func configureArtwork(avatarDimension: CGFloat, avatarBackgroundDimension: CGFloat) {
        addSubview(headerImageBackgroundView)
        headerImageBackgroundView.translatesAutoresizingMaskIntoConstraints = false
        headerImageBackgroundView.backgroundColor = .secondarySystemBackground

        addSubview(headerImageView)
        headerImageView.translatesAutoresizingMaskIntoConstraints = false
        headerImageView.contentMode = .scaleAspectFill
        headerImageView.clipsToBounds = true
        headerImageView.isUserInteractionEnabled = true

        headerImageView.addSubview(headerButton)
        headerButton.translatesAutoresizingMaskIntoConstraints = false
        headerButton.setBackgroundImage(.highlightedButtonBackground, for: .highlighted)

        headerButton.addAction(UIAction { [weak self] _ in self?.viewModel.presentHeader() }, for: .touchUpInside)
        headerButton.isEnabled = false

        addSubview(avatarBackgroundView)
        avatarBackgroundView.translatesAutoresizingMaskIntoConstraints = false
        avatarBackgroundView.backgroundColor = ContentCardStyle.pageBackground
        avatarBackgroundView.layer.cornerRadius = avatarBackgroundDimension / 2

        avatarBackgroundView.addSubview(avatarImageView)
        avatarImageView.translatesAutoresizingMaskIntoConstraints = false
        avatarImageView.contentMode = .scaleAspectFill
        avatarImageView.clipsToBounds = true
        avatarImageView.isUserInteractionEnabled = true
        avatarImageView.layer.cornerRadius = avatarDimension / 2

        avatarImageView.addSubview(avatarButton)
        avatarButton.translatesAutoresizingMaskIntoConstraints = false
        avatarButton.setBackgroundImage(.highlightedButtonBackground, for: .highlighted)

        avatarButton.addAction(UIAction { [weak self] _ in
            guard let self = self, let url = self.avatarImageView.loadedURL else { return }
            self.avatarImageView.tag = url.hashValue
            self.viewModel.presentAvatar(at: url)
        }, for: .touchUpInside)
    }

    func configureRelationshipButtons() {
        addSubview(relationshipButtonsStackView)
        relationshipButtonsStackView.translatesAutoresizingMaskIntoConstraints = false
        relationshipButtonsStackView.isHidden = true
        relationshipButtonsStackView.spacing = .compactSpacing
        relationshipButtonsStackView.alignment = .center
        relationshipButtonsStackView.addArrangedSubview(UIView())

        for button in [directMessageButton, notifyButton, unnotifyButton, followButton, unfollowButton] {
            relationshipButtonsStackView.addArrangedSubview(button)
            var configuration = UIButton.Configuration.filled()
            configuration.cornerStyle = .capsule
            configuration.baseBackgroundColor = .secondarySystemFill
            configuration.baseForegroundColor = tintColor
            configuration.contentInsets = .init(
                top: .compactSpacing,
                leading: .defaultSpacing,
                bottom: .compactSpacing,
                trailing: .defaultSpacing)
            configuration.imagePadding = .compactSpacing
            configuration.titleLineBreakMode = .byWordWrapping
            configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                var attributes = attributes
                attributes.font = .preferredFont(forTextStyle: .headline)
                return attributes
            }
            button.configuration = configuration
            button.titleLabel?.adjustsFontForContentSizeCategory = true
            let minimumHeight = button.heightAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension)
            minimumHeight.priority = .justBelowMax
            minimumHeight.isActive = true
        }

        configureRelationshipActions()
    }

    func configureIdentityPanel(_ identityPanel: UIView,
                                stackView identityStackView: UIStackView,
                                accountSpacer: UIView,
                                statisticsSpacer: UIView) {
        addSubview(identityPanel)
        identityPanel.translatesAutoresizingMaskIntoConstraints = false
        identityPanel.insetsLayoutMarginsFromSafeArea = false
        ContentCardStyle.installBackground(in: identityPanel)
        identityPanel.addSubview(identityStackView)
        identityStackView.translatesAutoresizingMaskIntoConstraints = false
        identityStackView.axis = .vertical
        identityStackView.spacing = .defaultSpacing

        configureIdentityLabels(in: identityStackView, accountSpacer: accountSpacer)
        configureStatistics(in: identityStackView, statisticsSpacer: statisticsSpacer)
        configureProfileDetails(in: identityStackView)
    }

    func constrainHeaderContent(identityPanel: UIView,
                                identityStackView: UIStackView,
                                tabsStackView: UIStackView,
                                avatarDimension: CGFloat,
                                avatarBackgroundDimension: CGFloat) {
        NSLayoutConstraint.activate(
            artworkConstraints(avatarDimension: avatarDimension, avatarBackgroundDimension: avatarBackgroundDimension)
                + panelConstraints(
                    identityPanel: identityPanel,
                    identityStackView: identityStackView,
                    tabsStackView: tabsStackView))
    }
}

private extension AccountHeaderView {
    func configureRelationshipActions() {
        directMessageButton.configuration?.image = UIImage(systemName: "envelope")
        directMessageButton.accessibilityLabel = NSLocalizedString("account.direct-message", comment: "")
        directMessageButton.addAction(
            UIAction { [weak self] _ in self?.viewModel.sendDirectMessage() },
            for: .touchUpInside)

        followButton.configuration?.image = UIImage(systemName: "person.badge.plus")
        followButton.isHidden = true
        followButton.addAction(
            UIAction { [weak self] _ in self?.viewModel.accountViewModel?.follow() },
            for: .touchUpInside)

        unfollowButton.configuration?.image = UIImage(systemName: "checkmark")
        unfollowButton.configuration?.title = NSLocalizedString("account.following", comment: "")
        unfollowButton.isHidden = true
        unfollowButton.addAction(
            UIAction { [weak self] _ in self?.viewModel.accountViewModel?.confirmUnfollow() },
            for: .touchUpInside)

        notifyButton.configuration?.image = UIImage(systemName: "bell")
        notifyButton.accessibilityLabel = NSLocalizedString("account.notify", comment: "")
        notifyButton.configuration?.baseForegroundColor = .secondaryLabel
        notifyButton.isHidden = true
        notifyButton.addAction(
            UIAction { [weak self] _ in self?.viewModel.accountViewModel?.notify() },
            for: .touchUpInside)

        unnotifyButton.configuration?.image = UIImage(systemName: "bell.fill")
        unnotifyButton.accessibilityLabel = NSLocalizedString("account.unnotify", comment: "")
        unnotifyButton.isHidden = true
        unnotifyButton.addAction(
            UIAction { [weak self] _ in self?.viewModel.accountViewModel?.unnotify() },
            for: .touchUpInside)
    }

    func configureIdentityLabels(in identityStackView: UIStackView, accountSpacer: UIView) {
        identityStackView.addArrangedSubview(displayNameLabel)
        displayNameLabel.numberOfLines = 0
        displayNameLabel.lineBreakMode = .byWordWrapping
        displayNameLabel.font = .preferredFont(forTextStyle: .headline)
        displayNameLabel.adjustsFontForContentSizeCategory = true

        identityStackView.addArrangedSubview(accountStackView)
        accountStackView.spacing = .compactSpacing
        accountStackView.alignment = .center
        accountStackView.isAccessibilityElement = true

        let accountIdentityStackView = UIStackView(arrangedSubviews: [accountLabel, lockedImageView])
        accountIdentityStackView.alignment = .firstBaseline
        accountIdentityStackView.spacing = .compactSpacing
        accountStackView.addArrangedSubview(accountIdentityStackView)
        accountLabel.numberOfLines = 0
        accountLabel.lineBreakMode = .byCharWrapping
        accountLabel.font = .preferredFont(forTextStyle: .subheadline)
        accountLabel.adjustsFontForContentSizeCategory = true
        accountLabel.textColor = .secondaryLabel

        lockedImageView.image = UIImage(
            systemName: "lock.fill",
            withConfiguration: UIImage.SymbolConfiguration(scale: .small))
        lockedImageView.tintColor = .secondaryLabel
        lockedImageView.contentMode = .scaleAspectFit
        lockedImageView.setContentHuggingPriority(.required, for: .horizontal)
        lockedImageView.setContentCompressionResistancePriority(.required, for: .horizontal)

        accountStackView.addArrangedSubview(followsYouLabel)
        followsYouLabel.text = NSLocalizedString("account.follows-you", comment: "")
        followsYouLabel.isHidden = true

        accountStackView.addArrangedSubview(mutedLabel)
        mutedLabel.text = NSLocalizedString("account.muted", comment: "")
        mutedLabel.isHidden = true

        accountStackView.addArrangedSubview(blockedLabel)
        blockedLabel.text = NSLocalizedString("account.blocked", comment: "")
        blockedLabel.isHidden = true

        for label in [followsYouLabel, mutedLabel, blockedLabel] {
            label.numberOfLines = 0
            label.lineBreakMode = .byWordWrapping
            label.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        }
        accountStackView.addArrangedSubview(accountSpacer)
    }

    func configureStatistics(in identityStackView: UIStackView, statisticsSpacer: UIView) {
        identityStackView.addArrangedSubview(statusCountJoinedStackView)
        statusCountJoinedStackView.spacing = .compactSpacing
        statusCountJoinedStackView.alignment = .firstBaseline

        statusCountJoinedStackView.addArrangedSubview(statusCountLabel)
        statusCountLabel.numberOfLines = 0
        statusCountLabel.font = .preferredFont(forTextStyle: .footnote)
        statusCountLabel.adjustsFontForContentSizeCategory = true
        statusCountLabel.textColor = .secondaryLabel

        statusCountJoinedStackView.addArrangedSubview(statusCountJoinedSeparatorLabel)
        statusCountJoinedSeparatorLabel.font = .preferredFont(forTextStyle: .footnote)
        statusCountJoinedSeparatorLabel.adjustsFontForContentSizeCategory = true
        statusCountJoinedSeparatorLabel.textColor = .secondaryLabel
        statusCountJoinedSeparatorLabel.setContentHuggingPriority(.required, for: .horizontal)
        statusCountJoinedSeparatorLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        statusCountJoinedSeparatorLabel.text = "•"
        statusCountJoinedSeparatorLabel.isAccessibilityElement = false

        statusCountJoinedStackView.addArrangedSubview(joinedLabel)
        joinedLabel.numberOfLines = 0
        joinedLabel.font = .preferredFont(forTextStyle: .footnote)
        joinedLabel.adjustsFontForContentSizeCategory = true
        joinedLabel.textColor = .secondaryLabel

        statusCountJoinedStackView.addArrangedSubview(statisticsSpacer)
    }

    func configureProfileDetails(in identityStackView: UIStackView) {
        identityStackView.addArrangedSubview(fieldsStackView)
        fieldsStackView.axis = .vertical
        fieldsStackView.spacing = .hairline
        fieldsStackView.backgroundColor = .separator
        fieldsStackView.isHidden = true

        identityStackView.addArrangedSubview(noteTextView)
        noteTextView.backgroundColor = .clear
        noteTextView.textContainer.lineBreakMode = .byWordWrapping
        noteTextView.onLinkSelected = { [weak self] url in
            self?.viewModel.accountViewModel?.urlSelected(url)
        }

        identityStackView.addArrangedSubview(followStackView)
        followStackView.distribution = .fillEqually

        followingButton.addAction(
            UIAction { [weak self] _ in self?.viewModel.accountViewModel?.followingSelected() },
            for: .touchUpInside)
        followStackView.addArrangedSubview(followingButton)

        followersButton.addAction(
            UIAction { [weak self] _ in self?.viewModel.accountViewModel?.followersSelected() },
            for: .touchUpInside)
        followStackView.addArrangedSubview(followersButton)
    }

    func artworkConstraints(avatarDimension: CGFloat,
                            avatarBackgroundDimension: CGFloat) -> [NSLayoutConstraint] {
        let headerImageAspectRatioConstraint = headerImageView.heightAnchor.constraint(
            equalTo: headerImageView.widthAnchor,
            multiplier: 1 / 3)

        return [
            headerImageAspectRatioConstraint,
            headerImageView.topAnchor.constraint(equalTo: topAnchor),
            headerImageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            headerImageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            headerImageBackgroundView.leadingAnchor.constraint(equalTo: headerImageView.leadingAnchor),
            headerImageBackgroundView.topAnchor.constraint(equalTo: headerImageView.topAnchor),
            headerImageBackgroundView.trailingAnchor.constraint(equalTo: headerImageView.trailingAnchor),
            headerImageBackgroundView.bottomAnchor.constraint(equalTo: headerImageView.bottomAnchor),
            headerButton.leadingAnchor.constraint(equalTo: headerImageView.leadingAnchor),
            headerButton.topAnchor.constraint(equalTo: headerImageView.topAnchor),
            headerButton.bottomAnchor.constraint(equalTo: headerImageView.bottomAnchor),
            headerButton.trailingAnchor.constraint(equalTo: headerImageView.trailingAnchor),
            avatarBackgroundView.heightAnchor.constraint(equalToConstant: avatarBackgroundDimension),
            avatarBackgroundView.widthAnchor.constraint(equalToConstant: avatarBackgroundDimension),
            avatarBackgroundView.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            avatarBackgroundView.centerYAnchor.constraint(equalTo: headerImageView.bottomAnchor),
            avatarImageView.heightAnchor.constraint(equalToConstant: avatarDimension),
            avatarImageView.widthAnchor.constraint(equalToConstant: avatarDimension),
            avatarImageView.centerXAnchor.constraint(equalTo: avatarBackgroundView.centerXAnchor),
            avatarImageView.centerYAnchor.constraint(equalTo: avatarBackgroundView.centerYAnchor),
            avatarButton.leadingAnchor.constraint(equalTo: avatarImageView.leadingAnchor),
            avatarButton.topAnchor.constraint(equalTo: avatarImageView.topAnchor),
            avatarButton.bottomAnchor.constraint(equalTo: avatarImageView.bottomAnchor),
            avatarButton.trailingAnchor.constraint(equalTo: avatarImageView.trailingAnchor)
        ]
    }

    func panelConstraints(identityPanel: UIView,
                          identityStackView: UIStackView,
                          tabsStackView: UIStackView) -> [NSLayoutConstraint] {
        let tabsBottom = tabsStackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -.defaultSpacing)
        tabsBottom.priority = .justBelowMax
        let panelGuide = identityPanel.layoutMarginsGuide

        return [
            relationshipButtonsStackView.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
            identityPanel.leadingAnchor.constraint(
                equalTo: layoutMarginsGuide.leadingAnchor,
                constant: -ContentCardStyle.margins.leading),
            identityPanel.trailingAnchor.constraint(
                equalTo: layoutMarginsGuide.trailingAnchor,
                constant: ContentCardStyle.margins.trailing),
            identityStackView.topAnchor.constraint(equalTo: panelGuide.topAnchor),
            identityStackView.leadingAnchor.constraint(equalTo: panelGuide.leadingAnchor),
            identityStackView.trailingAnchor.constraint(equalTo: panelGuide.trailingAnchor),
            identityStackView.bottomAnchor.constraint(equalTo: panelGuide.bottomAnchor),
            tabsStackView.topAnchor.constraint(equalTo: identityPanel.bottomAnchor, constant: .compactSpacing),
            tabsStackView.leadingAnchor.constraint(
                equalTo: layoutMarginsGuide.leadingAnchor,
                constant: -ContentCardStyle.padding),
            tabsStackView.trailingAnchor.constraint(
                equalTo: layoutMarginsGuide.trailingAnchor,
                constant: ContentCardStyle.padding),
            tabsBottom
        ]
    }
}
