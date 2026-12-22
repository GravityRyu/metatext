// Copyright © 2020 Metabolist. All rights reserved.

import AVFoundation
import Combine
import Mastodon
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import ViewModels

final class NewStatusViewController: UIViewController {
    private let viewModel: NewStatusViewModel
    private let rootViewModel: RootViewModel?
    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private weak var activeInput: UIView?
    private var inputRevealPending = false
    private var lastViewportSize = CGSize.zero
    private let activityIndicatorView = UIActivityIndicatorView(style: .large)
    private let postButton = UIBarButtonItem(title: nil, style: .prominent, target: nil, action: nil)
    private let mediaSelections = PassthroughSubject<[PHPickerResult], Never>()
    private let imagePickerResults = PassthroughSubject<[UIImagePickerController.InfoKey: Any]?, Never>()
    private let documentPickerResults = PassthroughSubject<[URL]?, Never>()
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: NewStatusViewModel, rootViewModel: RootViewModel?) {
        self.viewModel = viewModel
        self.rootViewModel = rootViewModel

        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = ContentCardStyle.pageBackground

        view.addSubview(scrollView)
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        scrollView.addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical

        scrollView.addSubview(activityIndicatorView)
        activityIndicatorView.translatesAutoresizingMaskIntoConstraints = false
        activityIndicatorView.hidesWhenStopped = true

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stackView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            activityIndicatorView.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            activityIndicatorView.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor)
        ])

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .cancel,
            primaryAction: UIAction { [weak self] _ in self?.dismiss() })
        navigationItem.rightBarButtonItem = postButton

        let postActionTitle = self.postActionTitle(
            statusWord: viewModel.identityContext.appPreferences.statusWord,
            visibility: viewModel.visibility)

        postButton.primaryAction = UIAction(title: postActionTitle) { [weak self] _ in
            self?.viewModel.post()
        }

        #if !IS_SHARE_EXTENSION
        if let inReplyToViewModel = viewModel.inReplyToViewModel {
            let statusView = StatusView(configuration: .init(viewModel: inReplyToViewModel))
            ContentCardStyle.installBackground(in: statusView)

            statusView.isUserInteractionEnabled = false
            statusView.bodyView.isReadOnlyPreview = true
            statusView.accessibilityCustomActions = nil
            statusView.buttonsStackView.isHidden_stackViewSafe = true

            stackView.addArrangedSubview(statusView)
        }
        #endif

        observeEditing()
        setupViewModelBindings()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        let viewportSize = scrollView.bounds.inset(by: scrollView.adjustedContentInset).size

        if viewportSize != lastViewportSize {
            lastViewportSize = viewportSize
            scheduleInputReveal()
        }
    }
}

extension NewStatusViewController {
    static let newStatusPostedNotification = Notification.Name("com.metabolist.metatext.new-status-posted-notification")
}

extension NewStatusViewController: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        dismiss(animated: true) {
            self.mediaSelections.send(results)
        }
    }
}

extension NewStatusViewController: UIImagePickerControllerDelegate {
    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        dismiss(animated: true) {
            self.imagePickerResults.send(info)
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        dismiss(animated: true) {
            self.imagePickerResults.send(nil)
        }
    }
}

extension NewStatusViewController: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        documentPickerResults.send(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        documentPickerResults.send(nil)
    }
}

extension NewStatusViewController: UIPopoverPresentationControllerDelegate {
    func adaptivePresentationStyle(for controller: UIPresentationController,
                                   traitCollection: UITraitCollection) -> UIModalPresentationStyle {
        .none
    }
}

// Required by UIImagePickerController
extension NewStatusViewController: UINavigationControllerDelegate {}

private extension NewStatusViewController {
    func handle(event: NewStatusViewModel.Event) {
        switch event {
        case let .presentMediaPicker(compositionViewModel):
            presentMediaPicker(compositionViewModel: compositionViewModel)
        case let .presentCamera(compositionViewModel):
            #if !IS_SHARE_EXTENSION
            presentCamera(compositionViewModel: compositionViewModel)
            #endif
        case let .presentDocumentPicker(compositionViewModel):
            presentDocumentPicker(compositionViewModel: compositionViewModel)
        case let .presentEmojiPicker(tag):
            presentEmojiPicker(tag: tag)
        case let .editAttachment(attachmentViewModel, compositionViewModel):
            presentAttachmentEditor(
                attachmentViewModel: attachmentViewModel,
                compositionViewModel: compositionViewModel)
        case let .changeIdentity(identity):
            changeIdentity(identity)
        }
    }

    func apply(postingState: NewStatusViewModel.PostingState) {
        switch postingState {
        case .composing:
            activityIndicatorView.stopAnimating()
            stackView.isUserInteractionEnabled = true
            stackView.alpha = 1
        case .posting:
            activityIndicatorView.startAnimating()
            stackView.isUserInteractionEnabled = false
            stackView.alpha = 0.5
        case .done:
            NotificationCenter.default.post(.init(name: Self.newStatusPostedNotification))
            dismiss()
        }
    }

    func set(compositionViewModels: [CompositionViewModel]) {
        let hasReplyPreview = stackView.arrangedSubviews.first.map { !($0 is CompositionView) } ?? false
        let diff = compositionViewModels.map(\.id)
            .difference(from: stackView.arrangedSubviews.compactMap { ($0 as? CompositionView)?.id })

        for insertion in diff.insertions {
            guard case let .insert(index, id, _) = insertion,
                  let compositionViewModel = compositionViewModels.first(where: { $0.id == id })
                  else { continue }

            let compositionView = CompositionView(
                viewModel: compositionViewModel,
                parentViewModel: viewModel)
            let adjustedIndex = hasReplyPreview ? index + 1 : index

            stackView.insertArrangedSubview(compositionView, at: adjustedIndex)
            compositionView.textView.becomeFirstResponder()
        }

        for removal in diff.removals {
            guard case let .remove(_, id, _) = removal,
                  let index = stackView.arrangedSubviews.firstIndex(where: { ($0 as? CompositionView)?.id == id })
            else { continue }

            let draft = stackView.arrangedSubviews[index]

            if let activeInput, activeInput.isFirstResponder, activeInput.isDescendant(of: draft) {
                let previousDraft = stackView.arrangedSubviews.prefix(index).last { $0 is CompositionView }
                let nextDraft = stackView.arrangedSubviews.dropFirst(index + 1).first { $0 is CompositionView }
                ((previousDraft ?? nextDraft) as? CompositionView)?.textView.becomeFirstResponder()
            }

            draft.removeFromSuperview()
        }

        for compositionView in stackView.arrangedSubviews.compactMap({ $0 as? CompositionView }) {
            compositionView.removeButton.isHidden_stackViewSafe = compositionViewModels.count == 1
            compositionView.inReplyToView.isHidden_stackViewSafe = compositionView === stackView.arrangedSubviews.first
                && !hasReplyPreview
            compositionView.hasReplyFollowingView.isHidden_stackViewSafe =
                compositionView === stackView.arrangedSubviews.last
        }
    }

    func dismiss() {
        if let extensionContext = extensionContext {
            extensionContext.completeRequest(returningItems: nil)
        } else {
            rootViewModel?.navigationViewModel?.presentedNewStatusViewModel = nil
        }
    }

    func setupViewModelBindings() {
        viewModel.events
            .sink { [weak self] in self?.handle(event: $0) }
            .store(in: &cancellables)
        viewModel.$canPost
            .sink { [weak self] in self?.postButton.isEnabled = $0 }
            .store(in: &cancellables)
        viewModel.$compositionViewModels
            .sink { [weak self] in self?.set(compositionViewModels: $0) }
            .store(in: &cancellables)
        viewModel.$postingState
            .sink { [weak self] in self?.apply(postingState: $0) }
            .store(in: &cancellables)
        viewModel.$alertItem
            .compactMap { $0 }
            .sink { [weak self] alertItem in
                guard let self = self else { return }

                if self.presentedViewController != nil {
                    self.dismiss(animated: true) {
                        self.present(alertItem: alertItem)
                    }
                } else {
                    self.present(alertItem: alertItem)
                }
            }
            .store(in: &cancellables)
        viewModel.$visibility.removeDuplicates().sink { [weak self] in
            guard let self = self else { return }

            let postActionTitle = self.postActionTitle(
                statusWord: self.viewModel.identityContext.appPreferences.statusWord,
                visibility: $0)

            self.postButton.primaryAction = UIAction(title: postActionTitle) { [weak self] _ in
                self?.viewModel.post()
            }
        }
        .store(in: &cancellables)
    }

    func presentMediaPicker(compositionViewModel: CompositionViewModel) {
        mediaSelections.first().sink { [weak self] in
            self?.viewModel.attach(itemProviders: $0.map(\.itemProvider), to: compositionViewModel)
        }
        .store(in: &cancellables)

        var configuration = PHPickerConfiguration()

        configuration.preferredAssetRepresentationMode = .current
        configuration.selectionLimit = CompositionViewModel.maxAttachmentCount

        if !compositionViewModel.canAddNonImageAttachment {
            configuration.filter = .images
            configuration.selectionLimit = CompositionViewModel.maxAttachmentCount
                - compositionViewModel.attachmentViewModels.count
                - compositionViewModel.attachmentUploadViewModels.count
        }

        let picker = PHPickerViewController(configuration: configuration)

        picker.modalPresentationStyle = .overFullScreen
        picker.delegate = self
        present(picker, animated: true)
    }

    #if !IS_SHARE_EXTENSION
    func presentCamera(compositionViewModel: CompositionViewModel) {
        if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
            let alertController = UIAlertController(
                title: NSLocalizedString("camera-access.title", comment: ""),
                message: NSLocalizedString("camera-access.description", comment: ""),
                preferredStyle: .alert)

            let openSystemSettingsAction = UIAlertAction(
                title: NSLocalizedString("camera-access.open-system-settings", comment: ""),
                style: .default) { _ in
                guard let settingsUrl = URL(string: UIApplication.openSettingsURLString) else { return }

                UIApplication.shared.open(settingsUrl)
            }
            let cancelAction = UIAlertAction(title: NSLocalizedString("cancel", comment: ""), style: .cancel) { _ in }

            alertController.addAction(openSystemSettingsAction)
            alertController.addAction(cancelAction)
            present(alertController, animated: true)

            return
        }

        imagePickerResults.first().sink { [weak self] in
            guard let self = self, let info = $0 else { return }

            if let url = info[.mediaURL] as? URL, let itemProvider = NSItemProvider(contentsOf: url) {
                self.viewModel.attach(itemProviders: [itemProvider], to: compositionViewModel)
            } else if let image = info[.editedImage] as? UIImage ?? info[.originalImage] as? UIImage {
                self.viewModel.attach(itemProviders: [NSItemProvider(object: image)], to: compositionViewModel)
            }
        }
        .store(in: &cancellables)

        let picker = UIImagePickerController()

        picker.sourceType = .camera
        picker.modalPresentationStyle = .overFullScreen
        picker.delegate = self

        if compositionViewModel.canAddNonImageAttachment {
            picker.mediaTypes = [UTType.image.description, UTType.movie.description]
        } else {
            picker.mediaTypes = [UTType.image.description]
        }

        present(picker, animated: true)
    }
    #endif

    func presentDocumentPicker(compositionViewModel: CompositionViewModel) {
        documentPickerResults.first().sink { [weak self] in
            guard let self = self, let results = $0 else { return }

            let itemProviders = results.compactMap { result -> NSItemProvider? in
                guard result.startAccessingSecurityScopedResource() else { return nil }

                return NSItemProvider(contentsOf: result)
            }

            self.viewModel.attach(itemProviders: itemProviders, to: compositionViewModel)

            for result in results {
                result.stopAccessingSecurityScopedResource()
            }
        }
        .store(in: &cancellables)

        let documentPickerController = UIDocumentPickerViewController(forOpeningContentTypes: [.image, .movie, .audio])

        documentPickerController.delegate = self
        documentPickerController.allowsMultipleSelection = true
        documentPickerController.modalPresentationStyle = .overFullScreen
        present(documentPickerController, animated: true)
    }

    func presentEmojiPicker(tag: Int) {
        guard let fromView = view.viewWithTag(tag) else { return }

        if fromView.inputView == nil {
            let emojiPickerViewModel = EmojiPickerViewModel(identityContext: viewModel.identityContext)

            emojiPickerViewModel.$alertItem.assign(to: \.alertItem, on: viewModel).store(in: &cancellables)

            let emojiPickerController =
                EmojiPickerViewController(viewModel: emojiPickerViewModel) { [weak self, weak fromView] picker, emoji in
                    guard let textInput = fromView as? UITextInput,
                          let selectedTextRange = textInput.selectedTextRange
                    else { return }

                    textInput.replace(selectedTextRange, withText: emoji.escaped.appending(" "))

                    if (self?.presentedViewController as? UINavigationController)?.viewControllers.first === picker {
                        self?.dismiss(animated: true)
                    }
                } deletionAction: { [weak fromView] _ in
                    (fromView as? UITextInput)?.deleteBackward()
                } searchPresentationAction: { [weak self, weak fromView] picker, navigation in
                    guard let fromView else { return }

                    (fromView as? UITextView)?.inputView = nil
                    (fromView as? UITextField)?.inputView = nil
                    fromView.reloadInputViews()

                    navigation.view.removeFromSuperview()
                    navigation.preferredContentSize = CGSize(width: 100, height: 100)
                    picker.searchBar.becomeFirstResponder()
                    self?.present(navigation, animated: true)
                }

            let inputView = EmojiPickerInputView(
                picker: emojiPickerController,
                keyboardSize: keyboardSize(for: fromView))

            (fromView as? UITextView)?.inputView = inputView
            (fromView as? UITextField)?.inputView = inputView
            fromView.reloadInputViews()
        } else {
            (fromView as? UITextView)?.inputView = nil
            (fromView as? UITextField)?.inputView = nil
            restoreKeyboard(for: fromView)
        }
    }

    func restoreKeyboard(for input: UIView) {
        guard input.isFirstResponder else { return }

        guard (input as? UITextInput)?.markedTextRange == nil else {
            input.reloadInputViews()
            return
        }

        // Reloading alone can hide the Chinese keyboard's candidate bar.
        UIView.performWithoutAnimation {
            if !input.resignFirstResponder() || !input.becomeFirstResponder() {
                input.reloadInputViews()
            }
        }
    }

    func keyboardSize(for input: UIView) -> CGSize? {
        guard input.isFirstResponder, let window = view.window,
              let accessory = input.inputAccessoryView, accessory.window != nil
        else { return nil }

        // The keyboard guide includes the accessory. Match only the area below it.
        let keyboard = view.convert(view.keyboardLayoutGuide.layoutFrame, to: window)
        let height = window.bounds.maxY - keyboard.minY - accessory.bounds.height

        guard height > window.safeAreaInsets.bottom + .minimumButtonDimension else { return nil }

        return CGSize(width: window.bounds.width, height: height)
    }

    func presentAttachmentEditor(attachmentViewModel: AttachmentViewModel, compositionViewModel: CompositionViewModel) {
        let editAttachmentsView = EditAttachmentView { (attachmentViewModel, compositionViewModel) }
        let editAttachmentViewController = UIHostingController(rootView: editAttachmentsView)
        let navigationController = UINavigationController(rootViewController: editAttachmentViewController)

        navigationController.modalPresentationStyle = .overFullScreen
        present(navigationController, animated: true)
    }

    func changeIdentity(_ identity: Identity) {
        if viewModel.compositionViewModels.contains(where: { !$0.attachmentViewModels.isEmpty }) {
            let alertController = UIAlertController(
                title: nil,
                message: NSLocalizedString("compose.attachments-will-be-discarded", comment: ""),
                preferredStyle: .alert)

            let okAction = UIAlertAction(
                title: NSLocalizedString("ok", comment: ""),
                style: .destructive) { [weak self] _ in
                guard let self = self else { return }

                for compositionViewModel in self.viewModel.compositionViewModels {
                    compositionViewModel.discardAttachments()
                }

                self.viewModel.setIdentity(identity)
            }
            let cancelAction = UIAlertAction(title: NSLocalizedString("cancel", comment: ""), style: .cancel) { _ in }

            alertController.addAction(okAction)
            alertController.addAction(cancelAction)
            present(alertController, animated: true)
        } else {
            viewModel.setIdentity(identity)
        }
    }

    func observeEditing() {
        let center = NotificationCenter.default

        center.publisher(for: UITextView.textDidBeginEditingNotification)
            .merge(with: center.publisher(for: UITextView.textDidChangeNotification),
                   center.publisher(for: UITextField.textDidBeginEditingNotification),
                   center.publisher(for: UITextField.textDidChangeNotification))
            .sink { [weak self] notification in
                guard let self = self,
                      let input = notification.object as? UIView,
                      input.isDescendant(of: self.stackView) else { return }

                self.activeInput = input
                self.scheduleInputReveal()
            }
            .store(in: &cancellables)

        scrollView.publisher(for: \.contentSize)
            .removeDuplicates()
            .sink { [weak self] _ in self?.scheduleInputReveal() }
            .store(in: &cancellables)
    }

    func scheduleInputReveal() {
        guard activeInput != nil, !inputRevealPending else { return }

        // Text changes can arrive before the growing editor has updated the scroll view's content size.
        inputRevealPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            self.view.layoutIfNeeded()
            self.scrollView.layoutIfNeeded()
            self.stackView.layoutIfNeeded()
            self.activeInput?.layoutIfNeeded()
            self.inputRevealPending = false
            self.revealInputIfNeeded()
        }
    }

    func revealInputIfNeeded() {
        guard !scrollView.isDragging, !scrollView.isDecelerating,
              let input = activeInput, input.isFirstResponder,
              let draft = stackView.arrangedSubviews.first(where: { input.isDescendant(of: $0) }) as? CompositionView
        else { return }

        let insets = scrollView.adjustedContentInset
        let viewport = scrollView.bounds.inset(by: insets)
        let target = editingTarget(for: input, in: draft, viewportHeight: viewport.height)

        guard viewport.height > 0, !target.isNull else { return }

        let delta = max(0, target.maxY - viewport.maxY) + min(0, target.minY - viewport.minY)

        guard abs(delta) > .hairline else { return }

        let maxY = scrollView.contentSize.height - scrollView.bounds.height + insets.bottom
        let offset = max(-insets.top, min(maxY, scrollView.contentOffset.y + delta))
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: offset), animated: false)
    }

    func editingTarget(for input: UIView, in draft: CompositionView, viewportHeight: CGFloat) -> CGRect {
        let draftRect = scrollView.convert(draft.bounds, from: draft)
        let textView = draft.textView

        guard draftRect.height > viewportHeight else { return draftRect }
        guard input === textView, let selection = textView.selectedTextRange else {
            return scrollView.convert(input.bounds, from: input).insetBy(dx: 0, dy: -.defaultSpacing)
        }

        let caret = textView.caretRect(for: selection.end)
        var target = scrollView.convert(caret, from: textView).insetBy(dx: 0, dy: -.defaultSpacing)
        let tailHeight = draftRect.maxY - target.minY

        // At the end of a plain draft keep the remaining character count visible with the caret.
        if selection.isEmpty, textView.compare(selection.end, to: textView.endOfDocument) == .orderedSame,
           draft.pollView.isHidden, draft.attachmentsView.isHidden, draft.attachmentUploadsStackView.isHidden,
           tailHeight <= viewportHeight {
            target.size.height = max(target.height, tailHeight)
        }

        return target
    }

    func postActionTitle(statusWord: AppPreferences.StatusWord, visibility: Status.Visibility) -> String {
        switch (statusWord, visibility) {
        case (_, .direct):
            return NSLocalizedString("send", comment: "")
        case (.toot, _):
            return NSLocalizedString("toot", comment: "")
        case (.post, _):
            return NSLocalizedString("post", comment: "")
        }
    }
}
