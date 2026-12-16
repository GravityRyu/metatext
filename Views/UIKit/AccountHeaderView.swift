// Copyright © 2020 Metabolist. All rights reserved.

import SDWebImage
import UIKit
import ViewModels

final class AccountHeaderView: UIView {
    let headerImageBackgroundView = UIView()
    let headerImageView = SDAnimatedImageView()
    let headerButton = UIButton()
    let avatarBackgroundView = UIView()
    let avatarImageView = AvatarImageView()
    let avatarButton = UIButton()
    let relationshipButtonsStackView = UIStackView()
    let directMessageButton = UIButton()
    let followButton = UIButton(type: .system)
    let unfollowButton = UIButton(type: .system)
    let notifyButton = UIButton()
    let unnotifyButton = UIButton()
    let displayNameLabel = AnimatedAttachmentLabel()
    let accountStackView = UIStackView()
    let accountLabel = CopyableLabel()
    let lockedImageView = UIImageView()
    let followsYouLabel = CapsuleLabel()
    let mutedLabel = CapsuleLabel()
    let blockedLabel = CapsuleLabel()
    let statusCountJoinedStackView = UIStackView()
    let statusCountLabel = UILabel()
    let statusCountJoinedSeparatorLabel = UILabel()
    let joinedLabel = UILabel()
    let fieldsStackView = UIStackView()
    let noteTextView = TouchFallthroughTextView()
    let followStackView = UIStackView()
    let followingButton = UIButton()
    let followersButton = UIButton()
    let segmentedControl = UISegmentedControl()
    let unavailableLabel = UILabel()

    private let accountSpacer = UIView()
    private let statisticsSpacer = UIView()
    private let collectionMenuButton = UIButton(type: .system)
    private var actionsBesideAvatar = [NSLayoutConstraint]()
    private var actionsBelowAvatar = [NSLayoutConstraint]()
    private lazy var followButtonWidth = followButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 0)
    private lazy var unfollowButtonWidth = unfollowButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 0)

    var viewModel: ProfileViewModel {
        didSet {
            avatarImageView.setAvatar(viewModel.accountViewModel?.avatarRequest(profile: true))

            if let accountViewModel = viewModel.accountViewModel {
                headerImageView.sd_setImage(with: accountViewModel.headerURL) { [weak self] image, _, _, _ in
                    if let image = image, image.size != Self.missingHeaderImageSize {
                        self?.headerButton.isEnabled = true
                    }
                }
                headerImageView.tag = accountViewModel.headerURL.hashValue
                headerButton.accessibilityLabel = String.localizedStringWithFormat(
                    NSLocalizedString("account.header.accessibility-label-%@", comment: ""),
                    accountViewModel.displayName)
                avatarButton.accessibilityLabel = String.localizedStringWithFormat(
                    NSLocalizedString("account.avatar.accessibility-label-%@", comment: ""),
                    accountViewModel.displayName)

                if !accountViewModel.isSelf, let relationship = accountViewModel.relationship {
                    followsYouLabel.isHidden = !relationship.followedBy
                    mutedLabel.isHidden = !relationship.muting
                    blockedLabel.isHidden = !relationship.blocking
                    followButton.configuration?.title = NSLocalizedString(
                        accountViewModel.isLocked ? "account.request" : "account.follow",
                        comment: "")
                    followButton.isHidden = relationship.following || relationship.requested
                    unfollowButton.isHidden = !(relationship.following || relationship.requested)
                    unfollowButton.configuration?.title = NSLocalizedString(
                        relationship.requested ? "account.request.cancel" : "account.following",
                        comment: "")

                    if relationship.following, let notifying = relationship.notifying {
                        if notifying {
                            notifyButton.isHidden = true
                            unnotifyButton.isHidden = false
                        } else {
                            notifyButton.isHidden = false
                            unnotifyButton.isHidden = true
                        }
                    } else {
                        notifyButton.isHidden = true
                        unnotifyButton.isHidden = true
                    }

                    relationshipButtonsStackView.isHidden = false
                    unavailableLabel.isHidden = !relationship.blockedBy
                } else {
                    relationshipButtonsStackView.isHidden = true
                    followsYouLabel.isHidden = true
                    mutedLabel.isHidden = true
                    blockedLabel.isHidden = true
                    unavailableLabel.isHidden = true
                }

                displayNameLabel.isHidden = accountViewModel.displayName.isEmpty
                if !displayNameLabel.isHidden {
                    let mutableDisplayName = NSMutableAttributedString(string: accountViewModel.displayName)

                    mutableDisplayName.insert(emojis: accountViewModel.emojis,
                                              view: displayNameLabel,
                                              identityContext: viewModel.identityContext)
                    mutableDisplayName.resizeAttachments(toLineHeight: displayNameLabel.font.lineHeight)
                    displayNameLabel.attributedText = mutableDisplayName
                }

                accountLabel.text = accountViewModel.accountName
                lockedImageView.isHidden = !accountViewModel.isLocked

                var accountStackViewAccessibilityLabel = accountViewModel.accountName

                if !lockedImageView.isHidden {
                    accountStackViewAccessibilityLabel
                        .appendWithSeparator(NSLocalizedString("account.locked.accessibility-label", comment: ""))
                }

                if !followsYouLabel.isHidden, let followsYouText = followsYouLabel.text {
                    accountStackViewAccessibilityLabel.appendWithSeparator(followsYouText)
                }

                accountStackView.accessibilityLabel = accountStackViewAccessibilityLabel

                let statusCountFormat: String

                switch viewModel.identityContext.appPreferences.statusWord {
                case .toot:
                    statusCountFormat = NSLocalizedString("statuses.count.toot-%ld", comment: "")
                case .post:
                    statusCountFormat = NSLocalizedString("statuses.count.post-%ld", comment: "")
                }

                statusCountLabel.text = String.localizedStringWithFormat(
                    statusCountFormat,
                    accountViewModel.statusesCount)
                joinedLabel.text = String.localizedStringWithFormat(
                    NSLocalizedString("account.joined-%@", comment: ""),
                    Self.joinedDateFormatter.string(from: accountViewModel.joined))

                for view in fieldsStackView.arrangedSubviews {
                    fieldsStackView.removeArrangedSubview(view)
                    view.removeFromSuperview()
                }

                for identityProof in accountViewModel.identityProofs {
                    let fieldView = AccountFieldView(
                        name: identityProof.provider,
                        value: NSAttributedString(
                            string: identityProof.providerUsername,
                            attributes: [.link: identityProof.profileUrl]),
                        verifiedAt: identityProof.updatedAt,
                        emojis: [],
                        identityContext: viewModel.identityContext)

                    fieldView.valueTextView.onLinkSelected = { [weak self] url in
                        self?.viewModel.accountViewModel?.urlSelected(url)
                    }

                    fieldsStackView.addArrangedSubview(fieldView)
                }

                for field in accountViewModel.fields {
                    let fieldView = AccountFieldView(
                        name: field.name,
                        value: field.value.attributed,
                        verifiedAt: field.verifiedAt,
                        emojis: accountViewModel.emojis,
                        identityContext: viewModel.identityContext)

                    fieldView.valueTextView.onLinkSelected = { [weak self] url in
                        self?.viewModel.accountViewModel?.urlSelected(url)
                    }

                    fieldsStackView.addArrangedSubview(fieldView)
                }

                fieldsStackView.isHidden = accountViewModel.fields.isEmpty && accountViewModel.identityProofs.isEmpty

                let noteFont = UIFont.preferredFont(forTextStyle: .callout, compatibleWith: traitCollection)
                let mutableNote = NSMutableAttributedString(attributedString: accountViewModel.note)
                let noteRange = NSRange(location: 0, length: mutableNote.length)
                mutableNote.removeAttribute(.font, range: noteRange)
                mutableNote.addAttributes(
                    [.font: noteFont as Any,
                     .foregroundColor: UIColor.label],
                    range: noteRange)
                mutableNote.insert(emojis: accountViewModel.emojis,
                                   view: noteTextView,
                                   identityContext: viewModel.identityContext)
                mutableNote.resizeAttachments(toLineHeight: noteFont.lineHeight)
                noteTextView.attributedText = mutableNote
                noteTextView.isHidden = mutableNote.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

                applyFollowCounts(accountViewModel: accountViewModel)
                followStackView.isHidden = false
            } else {
                relationshipButtonsStackView.isHidden = true
                noteTextView.isHidden = true
                followStackView.isHidden = true
            }
        }
    }

    init(viewModel: ProfileViewModel) {
        self.viewModel = viewModel

        // Initial size is to avoid unsatisfiable constraint warning
        super.init(frame: .init(origin: .zero, size: .init(width: 300, height: 300)))

        initialSetup()

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: AccountHeaderView, _) in
            view.updateFonts()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()

        for button in [directMessageButton, followButton, unfollowButton, unnotifyButton] {
            button.configuration?.baseForegroundColor = tintColor
        }
    }

    func prepareForFitting(width: CGFloat, horizontalMargin: CGFloat) {
        let sideMargin = max(Self.minimumSideMargin, horizontalMargin)
        let contentWidth = width - sideMargin * 2
        guard contentWidth > 0 else { return }

        if directionalLayoutMargins.leading != sideMargin {
            directionalLayoutMargins = .init(top: 0, leading: sideMargin, bottom: 0, trailing: sideMargin)
        }

        let accessibilityLayout = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        updateRelationshipLayout(contentWidth: contentWidth, accessibilityLayout: accessibilityLayout)
        let accountItems = [accountLabel, followsYouLabel, mutedLabel, blockedLabel] as [UIView]
        let visibleAccountItems = (accountItems + [lockedImageView]).filter { !$0.isHidden }
        let accountWidth = visibleAccountItems.reduce(CGFloat.zero) { width, item in
            width + item.intrinsicContentSize.width + .compactSpacing
        }
        let stackAccount = accessibilityLayout || accountWidth > contentWidth
        if accountSpacer.isHidden != stackAccount {
            accountStackView.axis = stackAccount ? .vertical : .horizontal
            accountStackView.alignment = stackAccount ? .leading : .center
            accountSpacer.isHidden = stackAccount
        }

        let statisticsWidth = statusCountLabel.intrinsicContentSize.width + joinedLabel.intrinsicContentSize.width
            + statusCountJoinedSeparatorLabel.intrinsicContentSize.width + .compactSpacing * 3
        let stackStatistics = accessibilityLayout || statisticsWidth > contentWidth
        if statisticsSpacer.isHidden != stackStatistics {
            statusCountJoinedStackView.alignment = stackStatistics ? .fill : .firstBaseline
            statusCountJoinedStackView.axis = stackStatistics ? .vertical : .horizontal
            statusCountJoinedSeparatorLabel.isHidden = stackStatistics
            statisticsSpacer.isHidden = stackStatistics
        }

        let countWidth = max(followingButton.intrinsicContentSize.width, followersButton.intrinsicContentSize.width)
        let countAxis: NSLayoutConstraint.Axis = accessibilityLayout || countWidth * 2 > contentWidth
            ? .vertical : .horizontal
        if followStackView.axis != countAxis {
            followStackView.axis = countAxis
        }

        let stackFields = accessibilityLayout || contentWidth < 300
        for case let field as AccountFieldView in fieldsStackView.arrangedSubviews {
            field.setStackedLayout(stackFields)
        }

        let tabWidth = contentWidth + ContentCardStyle.padding * 2
        let statusWord = viewModel.identityContext.appPreferences.statusWord
        let segmentFont = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traitCollection)
        let segmentWidths: [CGFloat] = ProfileCollection.allCases.map { collection in
            let title = collection.title(statusWord: statusWord) as NSString
            let titleWidth = ceil(title.size(withAttributes: [.font: segmentFont]).width)

            return max(.minimumButtonDimension, titleWidth + .defaultSpacing * 2)
        }
        let minimumEqualWidth = (segmentWidths.max() ?? 0) * CGFloat(segmentWidths.count)
        let showCollectionMenu = accessibilityLayout || segmentWidths.reduce(0, +) > tabWidth
        let useContentWidths = !showCollectionMenu && minimumEqualWidth > tabWidth
        if segmentedControl.apportionsSegmentWidthsByContent != useContentWidths {
            segmentedControl.apportionsSegmentWidthsByContent = useContentWidths
        }
        if segmentedControl.isHidden != showCollectionMenu {
            segmentedControl.isHidden = showCollectionMenu
            collectionMenuButton.isHidden = !showCollectionMenu
        }
    }
}

private extension AccountHeaderView {
    static let avatarDimension = CGFloat.avatarDimension * 2
    static let avatarBackgroundDimension = avatarDimension + .compactSpacing * 2
    static let minimumSideMargin = ContentCardStyle.margins.leading
    static let missingHeaderImageSize = CGSize(width: 1, height: 1)
    static let joinedDateFormatter: DateFormatter = {
        let formatter = DateFormatter()

        formatter.dateStyle = .short

        return formatter
    }()

    func updateRelationshipLayout(contentWidth: CGFloat, accessibilityLayout: Bool) {
        let visibleButtons = relationshipButtonsStackView.arrangedSubviews
            .compactMap { $0 as? UIButton }
            .filter { !$0.isHidden }
        let titleButton = followButton.isHidden ? unfollowButton : followButton
        let hasVisibleTitle = !relationshipButtonsStackView.isHidden && !titleButton.isHidden
        let titleWidth = hasVisibleTitle ? relationshipTitleWidth(for: titleButton) : 0
        let otherWidth = visibleButtons.reduce(CGFloat.zero) { width, button in
            let buttonWidth = button === titleButton ? 0 : CGFloat.minimumButtonDimension
            return width + buttonWidth + .compactSpacing
        }
        let actionHeight = visibleButtons.reduce(CGFloat.minimumButtonDimension) { height, button in
            max(height, button.intrinsicContentSize.height)
        }
        let availableWidth = contentWidth - Self.avatarBackgroundDimension - .defaultSpacing
        let availableHeight = Self.avatarBackgroundDimension / 2 - .compactSpacing * 2
        let stackBelowAvatar = !relationshipButtonsStackView.isHidden
            && (accessibilityLayout
                || otherWidth + titleWidth + .compactSpacing > availableWidth
                || actionHeight > availableHeight)

        if hasVisibleTitle {
            let width = titleButton === followButton ? followButtonWidth : unfollowButtonWidth
            let rowWidth = stackBelowAvatar ? contentWidth : availableWidth
            let minimumWidth = max(.minimumButtonDimension, min(titleWidth, rowWidth - otherWidth))
            if width.constant != minimumWidth {
                width.constant = minimumWidth
            }
        }

        if stackBelowAvatar != actionsBelowAvatar[0].isActive {
            NSLayoutConstraint.deactivate(stackBelowAvatar ? actionsBesideAvatar : actionsBelowAvatar)
            NSLayoutConstraint.activate(stackBelowAvatar ? actionsBelowAvatar : actionsBesideAvatar)
        }
    }

    func relationshipTitleWidth(for button: UIButton) -> CGFloat {
        guard let configuration = button.configuration, let label = button.titleLabel else {
            return .minimumButtonDimension
        }

        let titleWidth = label.sizeThatFits(UIView.layoutFittingExpandedSize).width
        let imageWidth = button.imageView?.intrinsicContentSize.width ?? 0
        let insets = configuration.contentInsets
        return ceil(titleWidth + max(0, imageWidth) + configuration.imagePadding + insets.leading + insets.trailing)
    }

    func applyFollowCounts(accountViewModel: AccountViewModel) {
        followingButton.setAttributedLocalizedTitle(
            localizationKey: "account.following-count-%ld",
            count: accountViewModel.followingCount)
        followersButton.setAttributedLocalizedTitle(
            localizationKey: "account.followers-count-%ld",
            count: accountViewModel.followersCount)
    }

    func updateFonts() {
        updateRelationshipSymbols()

        let nameFont = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traitCollection)
        displayNameLabel.font = nameFont
        if let name = displayNameLabel.attributedText?.mutableCopy() as? NSMutableAttributedString {
            name.resizeAttachments(toLineHeight: nameFont.lineHeight)
            displayNameLabel.attributedText = name
        }

        if let note = noteTextView.attributedText?.mutableCopy() as? NSMutableAttributedString {
            let noteFont = UIFont.preferredFont(forTextStyle: .callout, compatibleWith: traitCollection)
            note.addAttribute(.font, value: noteFont, range: NSRange(location: 0, length: note.length))
            note.resizeAttachments(toLineHeight: noteFont.lineHeight)
            noteTextView.attributedText = note
        }

        if let accountViewModel = viewModel.accountViewModel {
            applyFollowCounts(accountViewModel: accountViewModel)
        }
    }

    func updateRelationshipSymbols() {
        let compactConfiguration = UIImage.SymbolConfiguration.inlineAction(
            compatibleWith: traitCollection,
            scale: .small)

        for button in [directMessageButton, followButton, unfollowButton] {
            button.configuration?.preferredSymbolConfigurationForImage = compactConfiguration
        }

        let bellConfiguration = UIImage.SymbolConfiguration.inlineAction(compatibleWith: traitCollection)
        notifyButton.configuration?.preferredSymbolConfigurationForImage = bellConfiguration
        unnotifyButton.configuration?.preferredSymbolConfigurationForImage = bellConfiguration
    }

    func configureCollectionControls() {
        let statusWord = viewModel.identityContext.appPreferences.statusWord
        let collections = ProfileCollection.allCases

        for (index, collection) in collections.enumerated() {
            segmentedControl.insertSegment(
                action: UIAction(title: collection.title(statusWord: statusWord)) { [weak self] _ in
                    self?.selectCollection(collection)
                },
                at: index,
                animated: false)
        }

        collectionMenuButton.configuration = .bordered()
        collectionMenuButton.configuration?.titleLineBreakMode = .byWordWrapping
        collectionMenuButton.titleLabel?.adjustsFontForContentSizeCategory = true
        collectionMenuButton.showsMenuAsPrimaryAction = true
        collectionMenuButton.isHidden = true
        updateCollectionSelection()
    }

    func selectCollection(_ collection: ProfileCollection) {
        viewModel.collection = collection
        updateCollectionSelection()
        viewModel.request(maxId: nil, minId: nil, search: nil)
    }

    func updateCollectionSelection() {
        let statusWord = viewModel.identityContext.appPreferences.statusWord
        let selectedCollection = viewModel.collection
        segmentedControl.selectedSegmentIndex = ProfileCollection.allCases.firstIndex(of: selectedCollection) ?? 0
        collectionMenuButton.configuration?.title = selectedCollection.title(statusWord: statusWord)
        collectionMenuButton.menu = UIMenu(
            options: .singleSelection,
            children: ProfileCollection.allCases.map { collection in
                UIAction(
                    title: collection.title(statusWord: statusWord),
                    state: collection == selectedCollection ? .on : .off) { [weak self] _ in
                    self?.selectCollection(collection)
                }
            })
    }

    // swiftlint:disable:next function_body_length
    func initialSetup() {
        let identityPanel = UIView()
        let identityStackView = UIStackView()
        let tabsStackView = UIStackView(arrangedSubviews: [segmentedControl, collectionMenuButton])
        let sideMargin = Self.minimumSideMargin

        insetsLayoutMarginsFromSafeArea = false
        directionalLayoutMargins = .init(top: 0, leading: sideMargin, bottom: 0, trailing: sideMargin)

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

        let avatarBackgroundViewDimension = Self.avatarBackgroundDimension

        addSubview(avatarBackgroundView)
        avatarBackgroundView.translatesAutoresizingMaskIntoConstraints = false
        avatarBackgroundView.backgroundColor = ContentCardStyle.pageBackground
        avatarBackgroundView.layer.cornerRadius = avatarBackgroundViewDimension / 2

        avatarBackgroundView.addSubview(avatarImageView)
        avatarImageView.translatesAutoresizingMaskIntoConstraints = false
        avatarImageView.contentMode = .scaleAspectFill
        avatarImageView.clipsToBounds = true
        avatarImageView.isUserInteractionEnabled = true
        avatarImageView.layer.cornerRadius = Self.avatarDimension / 2

        avatarImageView.addSubview(avatarButton)
        avatarButton.translatesAutoresizingMaskIntoConstraints = false
        avatarButton.setBackgroundImage(.highlightedButtonBackground, for: .highlighted)

        avatarButton.addAction(UIAction { [weak self] _ in
            guard let self = self, let url = self.avatarImageView.loadedURL else { return }
            self.avatarImageView.tag = url.hashValue
            self.viewModel.presentAvatar(at: url)
        }, for: .touchUpInside)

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

        updateRelationshipSymbols()

        addSubview(identityPanel)
        identityPanel.translatesAutoresizingMaskIntoConstraints = false
        identityPanel.insetsLayoutMarginsFromSafeArea = false
        ContentCardStyle.installBackground(in: identityPanel)
        identityPanel.addSubview(identityStackView)
        identityStackView.translatesAutoresizingMaskIntoConstraints = false
        identityStackView.axis = .vertical
        identityStackView.spacing = .defaultSpacing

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

        configureCollectionControls()
        addSubview(tabsStackView)
        tabsStackView.translatesAutoresizingMaskIntoConstraints = false
        tabsStackView.axis = .vertical

        for control in [followingButton, followersButton, segmentedControl, collectionMenuButton] as [UIControl] {
            let minimumHeight = control.heightAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension)
            minimumHeight.priority = .justBelowMax
            minimumHeight.isActive = true
        }

        for button in [followingButton, followersButton] {
            button.titleLabel?.numberOfLines = 0
            button.titleLabel?.lineBreakMode = .byWordWrapping
            button.titleLabel?.textAlignment = .center
        }

        identityStackView.addArrangedSubview(unavailableLabel)
        unavailableLabel.adjustsFontForContentSizeCategory = true
        unavailableLabel.font = .preferredFont(forTextStyle: .title3)
        unavailableLabel.textAlignment = .center
        unavailableLabel.numberOfLines = 0
        unavailableLabel.text = NSLocalizedString("account.unavailable", comment: "")
        unavailableLabel.isHidden = true

        let headerImageAspectRatioConstraint = headerImageView.heightAnchor.constraint(
            equalTo: headerImageView.widthAnchor,
            multiplier: 1 / 3)

        for button in [directMessageButton, notifyButton, unnotifyButton] {
            let width = button.widthAnchor.constraint(equalTo: button.heightAnchor)
            width.priority = .defaultHigh
            let minimumWidth = button.widthAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension)
            minimumWidth.priority = .justBelowMax
            NSLayoutConstraint.activate([width, minimumWidth])
        }

        for width in [followButtonWidth, unfollowButtonWidth] {
            width.priority = .justBelowMax
            width.isActive = true
        }

        let tabsBottom = tabsStackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -.defaultSpacing)
        tabsBottom.priority = .justBelowMax
        let panelGuide = identityPanel.layoutMarginsGuide
        actionsBesideAvatar = [
            relationshipButtonsStackView.leadingAnchor.constraint(
                equalTo: avatarBackgroundView.trailingAnchor,
                constant: .defaultSpacing),
            relationshipButtonsStackView.centerYAnchor.constraint(
                equalTo: headerImageView.bottomAnchor,
                constant: avatarBackgroundViewDimension / 4),
            identityPanel.topAnchor.constraint(equalTo: avatarBackgroundView.bottomAnchor, constant: .compactSpacing)
        ]
        actionsBelowAvatar = [
            relationshipButtonsStackView.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            relationshipButtonsStackView.topAnchor.constraint(
                equalTo: avatarBackgroundView.bottomAnchor,
                constant: .defaultSpacing),
            identityPanel.topAnchor.constraint(
                equalTo: relationshipButtonsStackView.bottomAnchor,
                constant: .compactSpacing)
        ]
        NSLayoutConstraint.activate(actionsBesideAvatar)

        NSLayoutConstraint.activate([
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
            avatarBackgroundView.heightAnchor.constraint(equalToConstant: avatarBackgroundViewDimension),
            avatarBackgroundView.widthAnchor.constraint(equalToConstant: avatarBackgroundViewDimension),
            avatarBackgroundView.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            avatarBackgroundView.centerYAnchor.constraint(equalTo: headerImageView.bottomAnchor),
            avatarImageView.heightAnchor.constraint(equalToConstant: Self.avatarDimension),
            avatarImageView.widthAnchor.constraint(equalToConstant: Self.avatarDimension),
            avatarImageView.centerXAnchor.constraint(equalTo: avatarBackgroundView.centerXAnchor),
            avatarImageView.centerYAnchor.constraint(equalTo: avatarBackgroundView.centerYAnchor),
            avatarButton.leadingAnchor.constraint(equalTo: avatarImageView.leadingAnchor),
            avatarButton.topAnchor.constraint(equalTo: avatarImageView.topAnchor),
            avatarButton.bottomAnchor.constraint(equalTo: avatarImageView.bottomAnchor),
            avatarButton.trailingAnchor.constraint(equalTo: avatarImageView.trailingAnchor),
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
        ])
    }
}
