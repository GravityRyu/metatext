// Copyright © 2020 Metabolist. All rights reserved.

import Combine
import Mastodon
import SDWebImage
import UIKit
import ViewModels

final class CompositionView: UIView {
    let avatarImageView = AvatarImageView()
    let changeIdentityButton = UIButton()
    private let identityLabel = AnimatedAttachmentLabel()
    let spoilerTextField = UITextField()
    let textView = ImagePastableTextView()
    let textViewPlaceholder = UILabel()
    let removeButton = UIButton(type: .close)
    let inReplyToView = UIView()
    let hasReplyFollowingView = UIView()
    let attachmentsView = AttachmentsView()
    let attachmentUploadsStackView = UIStackView()
    let pollView: CompositionPollView
    let markAttachmentsSensitiveView: MarkAttachmentsSensitiveView

    private let viewModel: CompositionViewModel
    private let parentViewModel: NewStatusViewModel
    private let footerStackView = UIStackView()
    private let visibilityButton = UIButton(type: .system)
    private let footerSpacer = UIView()
    private let remainingCharactersLabel = UILabel()
    private lazy var minimumTextHeight = textView.heightAnchor.constraint(
        greaterThanOrEqualToConstant: .minimumButtonDimension)
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: CompositionViewModel, parentViewModel: NewStatusViewModel) {
        self.viewModel = viewModel
        self.parentViewModel = parentViewModel

        markAttachmentsSensitiveView = MarkAttachmentsSensitiveView(viewModel: viewModel)
        pollView = CompositionPollView(viewModel: viewModel, parentViewModel: parentViewModel)

        super.init(frame: .zero)

        initialSetup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension CompositionView {
    var id: CompositionViewModel.Id { viewModel.id }
}

extension CompositionView: UITextViewDelegate {
    func textViewDidChange(_ textView: UITextView) {
        viewModel.text = textView.text

        if let textToSelectedRange = textView.textToSelectedRange {
            viewModel.textToSelectedRange = textToSelectedRange
        }
    }
}

private extension CompositionView {
    func initialSetup() {
        tag = viewModel.id.hashValue
        ContentCardStyle.installBackground(in: self)

        let stackView = UIStackView()
        let horizontalGuide = UIDevice.current.userInterfaceIdiom == .pad ? readableContentGuide : layoutMarginsGuide

        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical
        stackView.spacing = .defaultSpacing

        configureHeader(in: stackView)
        configureSpoilerTextField(in: stackView)
        configureTextView(in: stackView)
        configureAttachments(in: stackView)
        configureFooter(in: stackView)
        configureThread()
        bindContentWarning()
        bindAttachments()
        bindPoll()
        updateLayout()
        bindIdentity()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self,
                                 UITraitVerticalSizeClass.self]) { (view: Self, _) in
            view.updateLayout()
        }

        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: horizontalGuide.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: horizontalGuide.trailingAnchor),
            stackView.topAnchor.constraint(equalTo: layoutMarginsGuide.topAnchor),
            stackView.bottomAnchor.constraint(equalTo: layoutMarginsGuide.bottomAnchor)
        ])
    }

    func configureHeader(in stackView: UIStackView) {
        let headerView = UIStackView(arrangedSubviews: [avatarImageView, identityLabel, removeButton])
        headerView.alignment = .center
        headerView.spacing = .defaultSpacing

        avatarImageView.layer.cornerRadius = ContentCardStyle.avatarDimension / 2
        avatarImageView.clipsToBounds = true
        avatarImageView.setContentHuggingPriority(.required, for: .horizontal)

        identityLabel.numberOfLines = 0
        identityLabel.lineBreakMode = .byCharWrapping
        identityLabel.isAccessibilityElement = false

        changeIdentityButton.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(changeIdentityButton)
        changeIdentityButton.setBackgroundImage(.highlightedButtonBackground, for: .highlighted)
        changeIdentityButton.showsMenuAsPrimaryAction = true

        configureRemoveButton()
        stackView.addArrangedSubview(headerView)

        let headerDivider = UIView()
        headerDivider.backgroundColor = .separator
        stackView.addArrangedSubview(headerDivider)

        NSLayoutConstraint.activate([
            avatarImageView.heightAnchor.constraint(equalToConstant: ContentCardStyle.avatarDimension),
            avatarImageView.widthAnchor.constraint(equalTo: avatarImageView.heightAnchor),
            headerView.heightAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension),
            changeIdentityButton.leadingAnchor.constraint(equalTo: avatarImageView.leadingAnchor),
            changeIdentityButton.topAnchor.constraint(equalTo: headerView.topAnchor),
            changeIdentityButton.bottomAnchor.constraint(equalTo: headerView.bottomAnchor),
            changeIdentityButton.trailingAnchor.constraint(equalTo: identityLabel.trailingAnchor),
            headerDivider.heightAnchor.constraint(equalToConstant: .hairline)
        ])
    }

    func configureSpoilerTextField(in stackView: UIStackView) {
        let inputAccessoryView = CompositionInputAccessoryView(
            viewModel: viewModel,
            parentViewModel: parentViewModel,
            autocompleteQueryPublisher: viewModel.$contentWarningAutocompleteQuery.eraseToAnyPublisher())

        stackView.addArrangedSubview(spoilerTextField)
        spoilerTextField.borderStyle = .roundedRect
        spoilerTextField.adjustsFontForContentSizeCategory = true
        spoilerTextField.font = .preferredFont(forTextStyle: .body)
        spoilerTextField.placeholder = NSLocalizedString("status.spoiler-text-placeholder", comment: "")
        spoilerTextField.inputAccessoryView = inputAccessoryView
        spoilerTextField.tag = inputAccessoryView.tagForInputView
        spoilerTextField.text = viewModel.contentWarning
        spoilerTextField.isHidden_stackViewSafe = !viewModel.displayContentWarning
        spoilerTextField.addAction(
            UIAction { [weak self] _ in self?.spoilerTextFieldEditingChanged() },
            for: .editingChanged)

        inputAccessoryView.autocompleteSelections
            .sink { [weak self] in self?.spoilerTextAutocompleteSelected($0) }
            .store(in: &cancellables)
    }

    func configureTextView(in stackView: UIStackView) {
        let inputAccessoryView = CompositionInputAccessoryView(
            viewModel: viewModel,
            parentViewModel: parentViewModel,
            autocompleteQueryPublisher: viewModel.$autocompleteQuery.eraseToAnyPublisher())

        stackView.addArrangedSubview(textView)
        textView.keyboardType = .twitter
        textView.isScrollEnabled = false
        textView.backgroundColor = .clear
        textView.adjustsFontForContentSizeCategory = true
        textView.font = .preferredFont(forTextStyle: .body)
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.inputAccessoryView = inputAccessoryView
        textView.tag = inputAccessoryView.tagForInputView
        textView.text = viewModel.text
        textView.delegate = self

        textView.addSubview(textViewPlaceholder)
        textViewPlaceholder.translatesAutoresizingMaskIntoConstraints = false
        textViewPlaceholder.adjustsFontForContentSizeCategory = true
        textViewPlaceholder.font = .preferredFont(forTextStyle: .body)
        textViewPlaceholder.textColor = .secondaryLabel
        textViewPlaceholder.text = NSLocalizedString("compose.prompt", comment: "")
        textViewPlaceholder.numberOfLines = 0
        textViewPlaceholder.isAccessibilityElement = false
        textView.accessibilityLabel = textViewPlaceholder.text

        NSLayoutConstraint.activate([
            textViewPlaceholder.leadingAnchor.constraint(equalTo: textView.frameLayoutGuide.leadingAnchor),
            textViewPlaceholder.topAnchor.constraint(equalTo: textView.frameLayoutGuide.topAnchor),
            textViewPlaceholder.trailingAnchor.constraint(equalTo: textView.frameLayoutGuide.trailingAnchor),
            textView.heightAnchor.constraint(greaterThanOrEqualTo: textViewPlaceholder.heightAnchor),
            minimumTextHeight
        ])

        viewModel.$text.map(\.isEmpty)
            .sink { [weak self] in self?.textViewPlaceholder.isHidden_stackViewSafe = !$0 }
            .store(in: &cancellables)

        inputAccessoryView.autocompleteSelections
            .sink { [weak self] in self?.autocompleteSelected($0) }
            .store(in: &cancellables)
    }

    func configureAttachments(in stackView: UIStackView) {
        stackView.addArrangedSubview(attachmentsView)
        attachmentsView.isHidden_stackViewSafe = true
        stackView.addArrangedSubview(attachmentUploadsStackView)
        attachmentUploadsStackView.axis = .vertical
        attachmentUploadsStackView.isHidden_stackViewSafe = true
        stackView.addArrangedSubview(markAttachmentsSensitiveView)
        markAttachmentsSensitiveView.isHidden_stackViewSafe = true
        stackView.addArrangedSubview(pollView)
        pollView.isHidden_stackViewSafe = !viewModel.displayPoll
    }

    func configureRemoveButton() {
        removeButton.showsMenuAsPrimaryAction = true
        removeButton.menu = UIMenu(
            children: [
                UIAction(
                    title: NSLocalizedString("remove", comment: ""),
                    image: UIImage(systemName: "trash"),
                    attributes: .destructive) { [weak self] _ in
                    guard let self = self else { return }

                    self.parentViewModel.remove(viewModel: self.viewModel)
                }])
        removeButton.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        removeButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        let minimumRemoveWidth = removeButton.widthAnchor.constraint(
            greaterThanOrEqualToConstant: .minimumButtonDimension)
        minimumRemoveWidth.priority = .justBelowMax
        minimumRemoveWidth.isActive = true
        removeButton.heightAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension).isActive = true
    }

    func configureThread() {
        let threadGutter = UILayoutGuide()
        addLayoutGuide(threadGutter)
        for view in [inReplyToView, hasReplyFollowingView] {
            addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
            view.backgroundColor = .opaqueSeparator
            view.isUserInteractionEnabled = false
            view.widthAnchor.constraint(equalToConstant: .hairline).isActive = true
        }

        NSLayoutConstraint.activate([
            threadGutter.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            threadGutter.widthAnchor.constraint(equalToConstant: ContentCardStyle.insets.leading),
            threadGutter.topAnchor.constraint(equalTo: topAnchor),
            threadGutter.bottomAnchor.constraint(equalTo: bottomAnchor),
            inReplyToView.centerXAnchor.constraint(equalTo: threadGutter.centerXAnchor),
            inReplyToView.topAnchor.constraint(equalTo: topAnchor),
            inReplyToView.bottomAnchor.constraint(equalTo: avatarImageView.centerYAnchor),
            hasReplyFollowingView.centerXAnchor.constraint(equalTo: threadGutter.centerXAnchor),
            hasReplyFollowingView.topAnchor.constraint(equalTo: avatarImageView.centerYAnchor),
            hasReplyFollowingView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    func bindContentWarning() {
        viewModel.$displayContentWarning
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] show in
                guard let self = self else { return }

                let focusWarning = show && (self.textView.isFirstResponder || self.pollView.isEditingOption)
                if !show && self.spoilerTextField.isFirstResponder {
                    self.textView.becomeFirstResponder()
                }

                UIView.animate(withDuration: .zeroIfReduceMotion(.shortAnimationDuration)) {
                    self.spoilerTextField.isHidden_stackViewSafe = !show
                }

                if focusWarning {
                    self.spoilerTextField.becomeFirstResponder()
                }
            }
            .store(in: &cancellables)
    }

    func bindIdentity() {
        parentViewModel.$identityContext
            .map { context in context.$identity.map { ($0, context) } }
            .switchToLatest()
            .sink { [weak self] identity, context in
                guard let self = self else { return }

                let name = [identity.account?.displayName, identity.account?.username]
                    .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .first { !$0.isEmpty } ?? identity.handle
                let title = NSMutableAttributedString(string: name)

                title.insert(emojis: identity.account?.emojis ?? [], view: self.identityLabel, identityContext: context)
                title.resizeAttachments(toLineHeight: self.identityLabel.font.lineHeight)
                self.identityLabel.attributedText = title
                self.changeIdentityButton.accessibilityLabel = name
                self.changeIdentityButton.accessibilityValue = name == identity.handle ? nil : identity.handle
                self.avatarImageView.setAvatar(identity.avatarRequest(
                    animates: context.appPreferences.animateAvatars == .everywhere))
            }
            .store(in: &cancellables)

        parentViewModel.$identityContext
            .map { $0.$authenticatedOtherIdentities }
            .switchToLatest()
            .sink { [weak self] identities in
                guard let self = self else { return }

                let canSwitch = self.parentViewModel.canChangeIdentity && !identities.isEmpty
                self.changeIdentityButton.menu = canSwitch ? self.changeIdentityMenu(identities: identities) : nil
                self.changeIdentityButton.isUserInteractionEnabled = canSwitch
                self.changeIdentityButton.accessibilityTraits = canSwitch ? .button : .staticText
                self.changeIdentityButton.accessibilityHint = canSwitch
                    ? NSLocalizedString("compose.change-identity-button.accessibility-hint", comment: "") : nil
            }
            .store(in: &cancellables)
    }

    func bindAttachments() {
        viewModel.$attachmentViewModels
            .throttle(for: .seconds(TimeInterval.zeroIfReduceMotion(.shortAnimationDuration)),
                      scheduler: DispatchQueue.main,
                      latest: true)
            .sink { [weak self] attachmentViewModels in
                UIView.animate(withDuration: .zeroIfReduceMotion(.shortAnimationDuration)) {
                    self?.attachmentsView.viewModel = self?.viewModel
                    self?.attachmentsView.isHidden_stackViewSafe = attachmentViewModels.isEmpty
                    self?.markAttachmentsSensitiveView.isHidden_stackViewSafe = attachmentViewModels.isEmpty
                    self?.updateEditorHeight()
                }
            }
            .store(in: &cancellables)

        viewModel.$canAddAttachment
            .sink { [weak self] in self?.textView.canPasteImage = $0 }
            .store(in: &cancellables)

        viewModel.$attachmentUploadViewModels
            .throttle(for: .seconds(TimeInterval.zeroIfReduceMotion(.shortAnimationDuration)),
                      scheduler: DispatchQueue.main,
                      latest: true)
            .sink { [weak self] attachmentUploadViewModels in
                UIView.animate(withDuration: .zeroIfReduceMotion(.shortAnimationDuration)) {
                    self?.attachmentUploadsStackView.isHidden_stackViewSafe = attachmentUploadViewModels.isEmpty
                    self?.update(attachmentUploadViewModels: attachmentUploadViewModels)
                    self?.updateEditorHeight()
                }
            }
            .store(in: &cancellables)

        textView.pastedItemProviders.sink { [weak self] in
            guard let self = self else { return }

            self.viewModel.attach(itemProviders: [$0],
                                  parentViewModel: self.parentViewModel)
        }
        .store(in: &cancellables)
    }

    func bindPoll() {
        viewModel.$displayPoll
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] show in
                guard let self = self else { return }

                let focusPoll = show && (self.textView.isFirstResponder || self.spoilerTextField.isFirstResponder)
                if !show && self.pollView.isEditingOption {
                    self.textView.becomeFirstResponder()
                }

                UIView.animate(withDuration: .zeroIfReduceMotion(.shortAnimationDuration)) {
                    self.pollView.isHidden_stackViewSafe = !show
                    self.updateEditorHeight()
                }

                if focusPoll {
                    self.pollView.focusFirstOption()
                }
            }
            .store(in: &cancellables)
    }

    func configureFooter(in stackView: UIStackView) {
        stackView.addArrangedSubview(footerStackView)
        footerStackView.spacing = .defaultSpacing
        footerStackView.addArrangedSubview(visibilityButton)
        footerStackView.addArrangedSubview(footerSpacer)
        footerStackView.addArrangedSubview(remainingCharactersLabel)
        footerSpacer.heightAnchor.constraint(equalToConstant: 0).isActive = true
        footerStackView.setCustomSpacing(0, after: footerSpacer)

        var configuration = UIButton.Configuration.plain()
        configuration.buttonSize = .small
        configuration.contentInsets = .zero
        configuration.imagePadding = .compactSpacing
        configuration.indicator = .popup
        visibilityButton.configuration = configuration
        visibilityButton.showsMenuAsPrimaryAction = true
        visibilityButton.contentHorizontalAlignment = .leading
        visibilityButton.titleLabel?.adjustsFontForContentSizeCategory = true
        visibilityButton.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        visibilityButton.setContentCompressionResistancePriority(.justBelowMax, for: .horizontal)
        visibilityButton.heightAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension).isActive = true
        remainingCharactersLabel.setContentHuggingPriority(.required, for: .horizontal)
        remainingCharactersLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        parentViewModel.$visibility
            .removeDuplicates()
            .sink { [weak self] in self?.updateVisibility($0) }
            .store(in: &cancellables)

        viewModel.$remainingCharacters
            .removeDuplicates()
            .sink { [weak self] count in
                self?.remainingCharactersLabel.text = String(count)
                self?.remainingCharactersLabel.textColor = count < 0 ? .systemRed : .secondaryLabel
                self?.remainingCharactersLabel.accessibilityLabel = String.localizedStringWithFormat(
                    NSLocalizedString("compose.characters-remaining-accessibility-label-%ld", comment: ""),
                    count)
            }
            .store(in: &cancellables)
    }

    func updateVisibility(_ selectedVisibility: Status.Visibility) {
        var configuration = visibilityButton.configuration
        configuration?.image = UIImage(systemName: selectedVisibility.systemImageName)
        configuration?.title = selectedVisibility.title
        visibilityButton.configuration = configuration
        visibilityButton.accessibilityLabel = String.localizedStringWithFormat(
            NSLocalizedString("compose.visibility-button.accessibility-label-%@", comment: ""),
            selectedVisibility.title ?? "")
        visibilityButton.menu = UIMenu(children: Status.Visibility.allCasesExceptUnknown.reversed().map { visibility in
            UIAction(
                title: visibility.title ?? "",
                image: UIImage(systemName: visibility.systemImageName),
                discoverabilityTitle: visibility.description,
                state: visibility == selectedVisibility ? .on : .off) { [weak self] _ in
                self?.parentViewModel.visibility = visibility
            }
        })
    }

    func updateLayout() {
        identityLabel.updateFont(.preferredFont(forTextStyle: .subheadline, compatibleWith: traitCollection))

        let accessibilityLayout = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        footerSpacer.isHidden_stackViewSafe = accessibilityLayout
        footerStackView.axis = accessibilityLayout ? .vertical : .horizontal
        footerStackView.alignment = accessibilityLayout ? .leading : .center
        visibilityButton.configuration?.titleLineBreakMode = accessibilityLayout ? .byWordWrapping : .byTruncatingTail
        visibilityButton.configuration?.preferredSymbolConfigurationForImage = .inlineAction(
            compatibleWith: traitCollection)
        let font = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traitCollection)
        remainingCharactersLabel.font = .monospacedDigitSystemFont(ofSize: font.pointSize, weight: .regular)
        updateEditorHeight()
    }

    func updateEditorHeight() {
        let compact = traitCollection.verticalSizeClass == .compact
            || traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            || !pollView.isHidden || !attachmentsView.isHidden || !attachmentUploadsStackView.isHidden
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traitCollection)
        minimumTextHeight.constant = ceil(font.lineHeight * (compact ? 3 : 7))
    }

    func changeIdentityMenu(identities: [Identity]) -> UIMenu {
        let imageTransformer = SDImageRoundCornerTransformer(
            radius: .greatestFiniteMagnitude,
            corners: .allCorners,
            borderWidth: 0,
            borderColor: nil)

        return UIMenu(children: identities.map { identity in
            UIDeferredMenuElement { [weak self] completion in
                let action = UIAction(title: identity.handle) { [weak self] _ in
                    self?.parentViewModel.changeIdentity(identity)
                }

                if let image = identity.image {
                    SDWebImageManager.shared.loadImage(
                        with: image,
                        options: [.transformAnimatedImage],
                        context: [.imageTransformer: imageTransformer],
                        progress: nil) { (image, _, _, _, _, _) in
                        action.image = image

                        completion([action])
                    }
                } else {
                    completion([action])
                }
            }
        })
    }

    func spoilerTextFieldEditingChanged() {
        guard let text = spoilerTextField.text else { return }

        viewModel.contentWarning = text

        if let textToSelectedRange = spoilerTextField.textToSelectedRange {
            viewModel.contentWarningTextToSelectedRange = textToSelectedRange
        }
    }

    func autocompleteSelected(_ autocompleteText: String) {
        guard let autocompleteQuery = viewModel.autocompleteQuery,
              let queryRange = viewModel.textToSelectedRange.range(of: autocompleteQuery, options: .backwards),
              let textToSelectedRangeRange = viewModel.text.range(of: viewModel.textToSelectedRange)
        else { return }

        let replaced = viewModel.textToSelectedRange.replacingOccurrences(
            of: autocompleteQuery,
            with: autocompleteText.appending(" "),
            range: queryRange)

        textView.text = viewModel.text.replacingOccurrences(
            of: viewModel.textToSelectedRange,
            with: replaced,
            range: textToSelectedRangeRange)
        textViewDidChange(textView)
    }

    func spoilerTextAutocompleteSelected(_ autocompleteText: String) {
        guard let autocompleteQuery = viewModel.contentWarningAutocompleteQuery,
              let queryRange =
                viewModel.contentWarningTextToSelectedRange.range(of: autocompleteQuery, options: .backwards),
              let textToSelectedRangeRange =
                viewModel.contentWarning.range(of: viewModel.contentWarningTextToSelectedRange)
        else { return }

        let replaced = viewModel.contentWarningTextToSelectedRange.replacingOccurrences(
            of: autocompleteQuery,
            with: autocompleteText.appending(" "),
            range: queryRange)

        spoilerTextField.text = viewModel.contentWarning.replacingOccurrences(
            of: viewModel.contentWarningTextToSelectedRange,
            with: replaced,
            range: textToSelectedRangeRange)
        spoilerTextFieldEditingChanged()
    }

    func update(attachmentUploadViewModels: [AttachmentUploadViewModel]) {
        let diff = attachmentUploadViewModels.map(\.id)
            .difference(from: attachmentUploadsStackView
                            .arrangedSubviews
                            .compactMap { ($0 as? AttachmentUploadView)?.id })

        for insertion in diff.insertions {
            guard case let .insert(index, id, _) = insertion,
                  let attachmentUploadViewModel = attachmentUploadViewModels.first(where: { $0.id == id })
                  else { continue }

            let attachmentUploadView = AttachmentUploadView(viewModel: attachmentUploadViewModel)

            attachmentUploadsStackView.insertArrangedSubview(attachmentUploadView, at: index)
        }

        for removal in diff.removals {
            guard case let .remove(_, id, _) = removal,
                  let index = attachmentUploadsStackView.arrangedSubviews
                    .firstIndex(where: { ($0 as? AttachmentUploadView)?.id == id })
            else { continue }

            attachmentUploadsStackView.arrangedSubviews[index].removeFromSuperview()
        }
    }
}
