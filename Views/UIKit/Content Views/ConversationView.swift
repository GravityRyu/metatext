// Copyright © 2020 Metabolist. All rights reserved.

import Mastodon
import UIKit
import ViewModels

final class ConversationView: UIView {
    let avatarsView = ConversationAvatarsView()
    let displayNamesLabel = AnimatedAttachmentLabel()
    let unreadIndicator = UIImageView(image: UIImage(
                                        systemName: "circlebadge.fill",
                                        withConfiguration: UIImage.SymbolConfiguration(pointSize: .defaultSpacing)))
    let timeLabel = UILabel()
    let statusBodyView = StatusBodyView()

    private let namesTimeStackView = UIStackView()
    private let bodyDivider = UIView()
    private lazy var avatarWidth = avatarsView.widthAnchor.constraint(equalToConstant: ContentCardStyle.avatarDimension)
    private var conversationConfiguration: ConversationContentConfiguration

    init(configuration: ConversationContentConfiguration) {
        conversationConfiguration = configuration

        super.init(frame: .zero)

        initialSetup()
        applyConversationConfiguration()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension ConversationView {
    static func estimatedHeight(width: CGFloat,
                                identityContext: IdentityContext,
                                conversation: Conversation) -> CGFloat {
        let margins = ContentCardStyle.margins
        let nameHeight = UIFont.preferredFont(forTextStyle: .headline).lineHeight
        let headerHeight = max(ContentCardStyle.avatarDimension, nameHeight)
        let bodyHeight = conversation.lastStatus.map {
            StatusBodyView.estimatedHeight(
                width: max(1, width - margins.leading - margins.trailing),
                identityContext: identityContext,
                status: $0,
                configuration: .default,
                isReadOnlyPreview: true)
        } ?? 0

        return margins.top + headerHeight + margins.bottom
            + (bodyHeight > 0 ? .defaultSpacing * 2 + .hairline + bodyHeight : 0)
    }
}

extension ConversationView: UIContentView {
    var configuration: UIContentConfiguration {
        get { conversationConfiguration }
        set {
            guard let conversationConfiguration = newValue as? ConversationContentConfiguration else { return }

            self.conversationConfiguration = conversationConfiguration

            applyConversationConfiguration()
        }
    }
}

private extension ConversationView {
    // swiftlint:disable:next function_body_length
    func initialSetup() {
        let namesStackView = UIStackView(arrangedSubviews: [unreadIndicator, displayNamesLabel])
        namesStackView.spacing = .compactSpacing
        namesStackView.alignment = .center

        let headerView = UIStackView(arrangedSubviews: [avatarsView, namesTimeStackView])
        headerView.alignment = .center
        headerView.spacing = .defaultSpacing

        let containerStackView = UIStackView(arrangedSubviews: [headerView, bodyDivider, statusBodyView])

        addSubview(containerStackView)
        directionalLayoutMargins = ContentCardStyle.margins
        containerStackView.translatesAutoresizingMaskIntoConstraints = false
        containerStackView.axis = .vertical
        containerStackView.spacing = .defaultSpacing

        namesTimeStackView.spacing = .defaultSpacing
        namesTimeStackView.addArrangedSubview(namesStackView)
        namesTimeStackView.addArrangedSubview(timeLabel)

        displayNamesLabel.font = .preferredFont(forTextStyle: .headline)
        displayNamesLabel.adjustsFontForContentSizeCategory = true
        displayNamesLabel.numberOfLines = 0
        displayNamesLabel.lineBreakMode = .byWordWrapping
        displayNamesLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        displayNamesLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        unreadIndicator.contentMode = .scaleAspectFit
        unreadIndicator.setContentHuggingPriority(.required, for: .horizontal)
        unreadIndicator.setContentCompressionResistancePriority(.required, for: .horizontal)

        bodyDivider.backgroundColor = .separator
        statusBodyView.isReadOnlyPreview = true
        statusBodyView.isUserInteractionEnabled = false

        let dividerHeight = bodyDivider.heightAnchor.constraint(equalToConstant: .hairline)
        dividerHeight.priority = .justBelowMax

        NSLayoutConstraint.activate([
            containerStackView.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            containerStackView.topAnchor.constraint(equalTo: layoutMarginsGuide.topAnchor),
            containerStackView.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
            containerStackView.bottomAnchor.constraint(equalTo: layoutMarginsGuide.bottomAnchor),
            avatarWidth,
            avatarsView.heightAnchor.constraint(equalTo: avatarsView.widthAnchor),
            dividerHeight
        ])

        isAccessibilityElement = true
        updateHeaderLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in
            view.updateHeaderLayout()
            view.applyConversationConfiguration()
        }
    }

    func updateHeaderLayout() {
        timeLabel.updateInboxTimestampLayout(in: namesTimeStackView, compatibleWith: traitCollection)
        displayNamesLabel.font = .preferredFont(forTextStyle: .headline, compatibleWith: traitCollection)
    }

    func applyConversationConfiguration() {
        let viewModel = conversationConfiguration.viewModel
        let displayNames = ListFormatter.localizedString(byJoining: viewModel.accountViewModels.map(\.displayName))
        let mutableDisplayNames = NSMutableAttributedString(string: displayNames)

        mutableDisplayNames.insert(
            emojis: viewModel.accountViewModels.map(\.emojis).reduce([], +),
            view: displayNamesLabel,
            identityContext: viewModel.identityContext)
        mutableDisplayNames.resizeAttachments(toLineHeight: displayNamesLabel.font.lineHeight)

        unreadIndicator.isHidden = !viewModel.isUnread
        displayNamesLabel.attributedText = mutableDisplayNames
        timeLabel.setInboxTimestamp(viewModel.statusViewModel?.time,
                                    accessibilityTime: viewModel.statusViewModel?.accessibilityTime)
        statusBodyView.viewModel = viewModel.statusViewModel
        statusBodyView.isHidden = !statusBodyView.hasPreviewContent
        bodyDivider.isHidden = statusBodyView.isHidden
        avatarsView.viewModel = viewModel
        if viewModel.accountViewModels.isEmpty {
            avatarWidth.constant = 0
            avatarsView.isHidden = true
        } else {
            avatarsView.isHidden = false
            avatarWidth.constant = ContentCardStyle.avatarDimension
        }

        let accessibilityAttributedLabel = NSMutableAttributedString(attributedString: mutableDisplayNames)

        if viewModel.isUnread {
            accessibilityAttributedLabel.appendWithSeparator(NSLocalizedString("conversation.unread", comment: ""))
        }

        if !statusBodyView.isHidden,
           let statusBodyAccessibilityAttributedLabel = statusBodyView.accessibilityAttributedLabel,
           statusBodyAccessibilityAttributedLabel.length > 0 {
            accessibilityAttributedLabel.appendWithSeparator(statusBodyAccessibilityAttributedLabel)
        }

        if let accessibilityTime = viewModel.statusViewModel?.accessibilityTime {
            accessibilityAttributedLabel.appendWithSeparator(accessibilityTime)
        }

        self.accessibilityAttributedLabel = accessibilityAttributedLabel
    }
}

extension UILabel {
    func updateInboxTimestampLayout(in stackView: UIStackView, compatibleWith traits: UITraitCollection) {
        let stacksTimestamp = traits.preferredContentSizeCategory.isAccessibilityCategory
        stackView.axis = stacksTimestamp ? .vertical : .horizontal
        stackView.alignment = stacksTimestamp ? .fill : .top
        font = .preferredFont(forTextStyle: .subheadline, compatibleWith: traits)
        adjustsFontForContentSizeCategory = true
        textAlignment = .natural
        textColor = .secondaryLabel
        numberOfLines = stacksTimestamp ? 0 : 1
        setContentHuggingPriority(stacksTimestamp ? .defaultLow : .required, for: .horizontal)
        setContentCompressionResistancePriority(stacksTimestamp ? .defaultHigh : .justBelowMax, for: .horizontal)
    }

    func setInboxTimestamp(_ time: String?, accessibilityTime: String?) {
        text = time
        isHidden = time == nil
        accessibilityLabel = accessibilityTime
    }
}
