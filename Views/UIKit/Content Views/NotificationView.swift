// Copyright © 2020 Metabolist. All rights reserved.

import Mastodon
import UIKit
import ViewModels

final class NotificationView: UIView {
    private let iconImageView = UIImageView()
    private let avatarImageView = AvatarImageView()
    private let avatarButton = UIButton()
    private let typeLabel = AnimatedAttachmentLabel()
    private let timeLabel = UILabel()
    private let accountLabel = AnimatedAttachmentLabel()
    private let statusBodyView = StatusBodyView()
    private let metadataTimeStackView = UIStackView()
    private let bodyDivider = UIView()
    private var notificationConfiguration: NotificationContentConfiguration

    init(configuration: NotificationContentConfiguration) {
        notificationConfiguration = configuration

        super.init(frame: .zero)

        initialSetup()
        applyNotificationConfiguration()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension NotificationView {
    static func estimatedHeight(width: CGFloat,
                                identityContext: IdentityContext,
                                notification: MastodonNotification,
                                configuration: CollectionItem.StatusConfiguration?) -> CGFloat {
        let margins = ContentCardStyle.margins
        let headlineHeight = UIFont.preferredFont(forTextStyle: .headline).lineHeight
        let metadataHeight = UIFont.preferredFont(forTextStyle: .subheadline).lineHeight
        var height = margins.top + margins.bottom
            + max(ContentCardStyle.avatarDimension, headlineHeight + .compactSpacing + metadataHeight)

        if let status = notification.status {
            let bodyHeight = StatusBodyView.estimatedHeight(
                width: max(1, width - margins.leading - margins.trailing),
                identityContext: identityContext,
                status: status,
                configuration: configuration ?? .default,
                isReadOnlyPreview: true)
            if bodyHeight > 0 {
                height += .defaultSpacing * 2 + .hairline + bodyHeight
            }
        }

        return height
    }
}

extension NotificationView: UIContentView {
    var configuration: UIContentConfiguration {
        get { notificationConfiguration }
        set {
            guard let notificationConfiguration = newValue as? NotificationContentConfiguration else { return }

            self.notificationConfiguration = notificationConfiguration

            applyNotificationConfiguration()
        }
    }
}

private extension NotificationView {
    // swiftlint:disable function_body_length
    func initialSetup() {
        let eventStackView = UIStackView(arrangedSubviews: [iconImageView, typeLabel])
        eventStackView.alignment = .top
        eventStackView.spacing = .compactSpacing

        let metadataStackView = UIStackView(arrangedSubviews: [eventStackView, accountLabel])
        metadataStackView.axis = .vertical
        metadataStackView.spacing = .compactSpacing
        metadataTimeStackView.spacing = .defaultSpacing
        metadataTimeStackView.addArrangedSubview(metadataStackView)
        metadataTimeStackView.addArrangedSubview(timeLabel)

        let headerStackView = UIStackView(arrangedSubviews: [avatarImageView, metadataTimeStackView])
        headerStackView.alignment = .center
        headerStackView.spacing = .defaultSpacing
        let containerStackView = UIStackView(arrangedSubviews: [headerStackView, bodyDivider, statusBodyView])

        addSubview(containerStackView)
        directionalLayoutMargins = ContentCardStyle.margins
        containerStackView.translatesAutoresizingMaskIntoConstraints = false
        containerStackView.axis = .vertical
        containerStackView.spacing = .defaultSpacing

        iconImageView.contentMode = .scaleAspectFit
        iconImageView.setContentHuggingPriority(.required, for: .horizontal)
        iconImageView.setContentCompressionResistancePriority(.required, for: .horizontal)

        avatarImageView.layer.cornerRadius = ContentCardStyle.avatarDimension / 2
        avatarImageView.clipsToBounds = true

        avatarButton.translatesAutoresizingMaskIntoConstraints = false
        avatarImageView.addSubview(avatarButton)
        avatarImageView.isUserInteractionEnabled = true
        avatarButton.setBackgroundImage(.highlightedButtonBackground, for: .highlighted)

        avatarButton.addAction(
            UIAction { [weak self] _ in self?.notificationConfiguration.viewModel.accountSelected() },
            for: .touchUpInside)

        typeLabel.font = .preferredFont(forTextStyle: .headline)
        typeLabel.adjustsFontForContentSizeCategory = true
        typeLabel.numberOfLines = 0
        typeLabel.lineBreakMode = .byWordWrapping

        timeLabel.font = .preferredFont(forTextStyle: .subheadline)
        timeLabel.adjustsFontForContentSizeCategory = true
        timeLabel.textColor = .secondaryLabel
        timeLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        timeLabel.setContentHuggingPriority(.required, for: .horizontal)

        bodyDivider.backgroundColor = .separator
        statusBodyView.isReadOnlyPreview = true
        statusBodyView.isUserInteractionEnabled = false

        accountLabel.font = .preferredFont(forTextStyle: .subheadline)
        accountLabel.adjustsFontForContentSizeCategory = true
        accountLabel.textColor = .secondaryLabel
        accountLabel.numberOfLines = 0
        accountLabel.lineBreakMode = .byCharWrapping

        let dividerHeight = bodyDivider.heightAnchor.constraint(equalToConstant: .hairline)
        dividerHeight.priority = .justBelowMax

        NSLayoutConstraint.activate([
            containerStackView.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            containerStackView.topAnchor.constraint(equalTo: layoutMarginsGuide.topAnchor),
            containerStackView.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
            containerStackView.bottomAnchor.constraint(equalTo: layoutMarginsGuide.bottomAnchor),
            avatarImageView.widthAnchor.constraint(equalToConstant: ContentCardStyle.avatarDimension),
            avatarImageView.heightAnchor.constraint(equalTo: avatarImageView.widthAnchor),
            dividerHeight,
            avatarButton.leadingAnchor.constraint(equalTo: avatarImageView.leadingAnchor),
            avatarButton.topAnchor.constraint(equalTo: avatarImageView.topAnchor),
            avatarButton.bottomAnchor.constraint(equalTo: avatarImageView.bottomAnchor),
            avatarButton.trailingAnchor.constraint(equalTo: avatarImageView.trailingAnchor)
        ])

        isAccessibilityElement = true
        updateHeaderLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in
            view.updateHeaderLayout()
            view.applyNotificationConfiguration()
        }
    }

    func updateHeaderLayout() {
        let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        metadataTimeStackView.axis = isAccessibilitySize ? .vertical : .horizontal
        metadataTimeStackView.alignment = isAccessibilitySize ? .fill : .top
        typeLabel.font = .preferredFont(forTextStyle: .headline, compatibleWith: traitCollection)
        accountLabel.font = .preferredFont(forTextStyle: .subheadline, compatibleWith: traitCollection)
        timeLabel.numberOfLines = isAccessibilitySize ? 0 : 1
        timeLabel.textAlignment = .natural
    }

    func applyNotificationConfiguration() {
        let viewModel = notificationConfiguration.viewModel
        let account = viewModel.accountViewModel
        let includesNameInEvent: Bool

        avatarImageView.setAvatar(account.avatarRequest())
        iconImageView.tintColor = .secondaryLabel

        switch viewModel.type {
        case .follow:
            typeLabel.attributedText = "notifications.followed-you-%@".localizedBolding(
                displayName: account.displayName,
                emojis: account.emojis,
                label: typeLabel,
                identityContext: viewModel.identityContext)
            includesNameInEvent = true
        case .reblog:
            typeLabel.attributedText = "notifications.reblogged-your-status-%@".localizedBolding(
                displayName: account.displayName,
                emojis: account.emojis,
                label: typeLabel,
                identityContext: viewModel.identityContext)
            iconImageView.tintColor = .systemGreen
            includesNameInEvent = true
        case .favourite:
            typeLabel.attributedText = "notifications.favourited-your-status-%@".localizedBolding(
                displayName: account.displayName,
                emojis: account.emojis,
                label: typeLabel,
                identityContext: viewModel.identityContext)
            iconImageView.tintColor = .systemYellow
            includesNameInEvent = true
        case .poll:
            typeLabel.text = NSLocalizedString(
                account.isSelf
                    ? "notifications.your-poll-ended"
                    : "notifications.poll-ended",
                comment: "")
            includesNameInEvent = false
        case .followRequest:
            typeLabel.text = NSLocalizedString("preferences.notification-types.follow-request", comment: "")
            includesNameInEvent = false
        case .mention:
            typeLabel.text = NSLocalizedString("preferences.notification-types.mention", comment: "")
            includesNameInEvent = false
        case .status:
            typeLabel.attributedText = "notification.status-%@".localizedBolding(
                displayName: account.displayName,
                emojis: account.emojis,
                label: typeLabel,
                identityContext: viewModel.identityContext)
            includesNameInEvent = true
        case .unknown:
            typeLabel.attributedText = "notifications.unknown-%@".localizedBolding(
                displayName: account.displayName,
                emojis: account.emojis,
                label: typeLabel,
                identityContext: viewModel.identityContext)
            includesNameInEvent = true
        }

        if includesNameInEvent || account.displayName == account.accountName {
            accountLabel.text = account.accountName
        } else {
            let metadata = NSMutableAttributedString(string: account.displayName)
            metadata.appendWithSeparator(account.accountName)
            metadata.insert(emojis: account.emojis, view: accountLabel, identityContext: viewModel.identityContext)
            metadata.resizeAttachments(toLineHeight: accountLabel.font.lineHeight)
            accountLabel.attributedText = metadata
        }
        statusBodyView.viewModel = viewModel.statusViewModel
        statusBodyView.isHidden = !statusBodyView.hasPreviewContent
        bodyDivider.isHidden = statusBodyView.isHidden

        timeLabel.text = viewModel.time
        timeLabel.isHidden = timeLabel.text == nil
        timeLabel.accessibilityLabel = viewModel.accessibilityTime

        iconImageView.image = UIImage(
            systemName: viewModel.type.systemImageName,
            withConfiguration: UIImage.SymbolConfiguration(textStyle: .subheadline))

        let accessibilityAttributedLabel = typeLabel.attributedText.map(NSMutableAttributedString.init(attributedString:))
            ?? NSMutableAttributedString(string: typeLabel.text ?? "")

        if let accountText = accountLabel.attributedText {
            accessibilityAttributedLabel.appendWithSeparator(accountText)
        } else if let accountText = accountLabel.text {
            accessibilityAttributedLabel.appendWithSeparator(accountText)
        }

        if !statusBodyView.isHidden,
           let statusBodyAccessibilityAttributedLabel = statusBodyView.accessibilityAttributedLabel,
           statusBodyAccessibilityAttributedLabel.length > 0 {
            accessibilityAttributedLabel.appendWithSeparator(statusBodyAccessibilityAttributedLabel)
        }

        if let accessibilityTime = viewModel.accessibilityTime {
            accessibilityAttributedLabel.appendWithSeparator(accessibilityTime)
        }

        self.accessibilityAttributedLabel = accessibilityAttributedLabel

        accessibilityCustomActions = [
            UIAccessibilityCustomAction(
                name: NSLocalizedString("notification.accessibility.view-profile", comment: "")) { [weak self] _ in
                self?.notificationConfiguration.viewModel.accountSelected()

                return true
            }
        ]
    }
    // swiftlint:enable function_body_length
}
