// Copyright © 2021 Metabolist. All rights reserved.

import Combine
import SwiftUI
import ViewModels

final class MainNavigationViewController: UITabBarController {
    private let viewModel: NavigationViewModel
    private let rootViewModel: RootViewModel
    private let composeButton = UIButton(configuration: .clearGlass())
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: NavigationViewModel, rootViewModel: RootViewModel) {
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

        delegate = self
        setupComposeButton()

        viewModel.identityContext.$appPreferences.map(\.statusWord)
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] statusWord in
                self?.composeButton.accessibilityLabel = Self.composeAccessibilityLabel(for: statusWord)
            }
            .store(in: &cancellables)

        viewModel.$presentedNewStatusViewModel.sink { [weak self] in
            if let newStatusViewModel = $0 {
                self?.presentNewStatus(newStatusViewModel: newStatusViewModel)
            } else {
                self?.dismissNewStatus()
            }
        }
        .store(in: &cancellables)

        viewModel.$presentingSecondaryNavigation.sink { [weak self] in
            if $0 {
                self?.presentSecondaryNavigation()
            } else {
                self?.dismissSecondaryNavigation()
            }
        }
        .store(in: &cancellables)

        viewModel.identityContext.$identity.map(\.pending)
            .removeDuplicates()
            .sink { [weak self] in self?.setupViewControllers(pending: $0) }
            .store(in: &cancellables)

        viewModel.navigations
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.handle(navigation: $0) }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIScene.willEnterForegroundNotification)
            .debounce(for: .seconds(Self.refreshFromBackgroundDebounceInterval), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.viewModel.refreshIdentity() }
            .store(in: &cancellables)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        viewModel.refreshIdentity()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        let frame = composeButtonFrame
        if composeButton.frame != frame {
            composeButton.frame = frame
        }

        updateComposeOverlay()
    }

    func updateComposeOverlay() {
        updateComposeButtonVisibility()

        if let pageController = visibleTabController as? UIPageViewController {
            pageController.viewControllers?.forEach { ($0 as? ComposeClearanceAdjusting)?.updateComposeClearance() }
        } else {
            (visibleTabController as? ComposeClearanceAdjusting)?.updateComposeClearance()
        }
    }

    func composeClearance(for scrollView: UIScrollView) -> CGFloat {
        updateComposeButtonVisibility()

        guard !composeButton.isHidden,
              !composeButton.bounds.isEmpty,
              let window = composeButton.window,
              scrollView.window === window
        else { return 0 }

        let viewportBottom = scrollView.convert(scrollView.bounds, to: view).maxY
        let systemBottomInset = scrollView.adjustedContentInset.bottom - scrollView.contentInset.bottom
        let gap = viewportBottom - systemBottomInset - composeButton.frame.minY + .composeButtonSpacing

        return max(0, ceil(gap))
    }
}

extension MainNavigationViewController: UITabBarControllerDelegate {
    func tabBarController(_ tabBarController: UITabBarController,
                          shouldSelect viewController: UIViewController) -> Bool {
        if viewController === selectedViewController,
           let navigationController = viewController as? UINavigationController,
           navigationController.viewControllers.count == 1 {
            (navigationController.viewControllers.first as? ScrollableToTop)?.scrollToTop(animated: true)
        }

        return true
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        updateComposeOverlay()
    }
}

extension MainNavigationViewController: UIAdaptivePresentationControllerDelegate {
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        viewModel.presentingSecondaryNavigation = false
    }
}

extension MainNavigationViewController: NavigationHandling {
    func handle(navigation: Navigation) {
        switch navigation {
        case .notification:
            let index = NavigationViewModel.Tab.notifications.rawValue

            guard let viewControllers = viewControllers,
                  viewControllers.count > index,
                let notificationsNavigationController = viewControllers[index] as? UINavigationController,
                let notificationsViewController =
                    notificationsNavigationController.viewControllers.first as? NotificationsViewController
            else { break }

            selectedIndex = index
            notificationsNavigationController.popToRootViewController(animated: false)
            notificationsViewController.handle(navigation: navigation)
        default:
            ((selectedViewController as? UINavigationController)?
                .topViewController as? NavigationHandling)?
                .handle(navigation: navigation)
        }
    }
}

private extension MainNavigationViewController {
    static let secondaryNavigationViewTag = UUID().hashValue
    static let newStatusViewTag = UUID().hashValue
    static let refreshFromBackgroundDebounceInterval: TimeInterval = 30

    var visibleTabController: UIViewController? {
        (selectedViewController as? UINavigationController)?.topViewController
    }

    var composeButtonFrame: CGRect {
        let bar = bottomTabBarContentFrame
        let content = contentLayoutGuide.layoutFrame
        let diameter = bar?.height ?? .composeButtonDimension
        let right = bar?.maxX ?? content.maxX - .composeButtonSpacing
        let centerY = content.maxY - .composeButtonSpacing - .composeButtonDimension / 2

        return CGRect(x: right - diameter, y: centerY - diameter / 2, width: diameter, height: diameter)
    }

    var bottomTabBarContentFrame: CGRect? {
        guard !isTabBarHidden, !tabBar.isHidden, tabBar.window != nil else { return nil }

        let barFrame = tabBar.convert(tabBar.bounds, to: view)

        guard barFrame.midY > view.bounds.midY, barFrame.intersects(view.bounds) else { return nil }

        // The tab bar itself includes the bottom safe area. Measure the visible capsule instead.
        return tabBar.subviews.lazy
            .filter { !$0.isHidden && $0.alpha > 0 && !$0.subviews.isEmpty }
            .map { $0.convert($0.bounds, to: self.view) }
            .filter { !$0.isEmpty && $0.width > $0.height && $0.width < barFrame.width && $0.intersects(barFrame) }
            .max { $0.width < $1.width }
    }

    func setupViewControllers(pending: Bool) {
        var controllers: [UIViewController] = [
            TimelinesViewController(
                viewModel: viewModel,
                rootViewModel: rootViewModel)
        ]

        let showsAuthenticatedTabs = viewModel.identityContext.identity.authenticated && !pending

        if showsAuthenticatedTabs {
            controllers.append(ExploreViewController(viewModel: viewModel.exploreViewModel(),
                                                     rootViewModel: rootViewModel))
            controllers.append(NotificationsViewController(viewModel: viewModel, rootViewModel: rootViewModel))

            let conversationsViewController = TableViewController(
                viewModel: viewModel.conversationsViewModel(),
                rootViewModel: rootViewModel)

            conversationsViewController.tabBarItem = NavigationViewModel.Tab.messages.tabBarItem
            conversationsViewController.navigationItem.title = NavigationViewModel.Tab.messages.title

            controllers.append(conversationsViewController)
        }

        let secondaryNavigationButton = SecondaryNavigationButton(viewModel: viewModel, rootViewModel: rootViewModel)

        viewControllers = controllers.map { controller in
            controller.navigationItem.leftBarButtonItem = secondaryNavigationButton
            return UINavigationController(rootViewController: controller)
        }

        isTabBarHidden = !showsAuthenticatedTabs
        updateComposeOverlay()
    }

    func setupComposeButton() {
        composeButton.isHidden = true
        composeButton.accessibilityLabel = Self.composeAccessibilityLabel(
            for: viewModel.identityContext.appPreferences.statusWord)
        composeButton.configuration?.cornerStyle = .capsule
        composeButton.configuration?.contentInsets = .zero
        composeButton.configuration?.background.backgroundColor = UIColor(red: 0.61, green: 0.85, blue: 1, alpha: 0.55)
        composeButton.configuration?.image = UIImage(systemName: "paperplane")?.withTintColor(
            UIColor(red: 0.04, green: 0.18, blue: 0.32, alpha: 1),
            renderingMode: .alwaysOriginal)
        composeButton.configuration?.preferredSymbolConfigurationForImage =
            UIImage.SymbolConfiguration(pointSize: 22, weight: .medium)
        composeButton.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }

            self.viewModel.presentedNewStatusViewModel =
                self.rootViewModel.newStatusViewModel(identityContext: self.viewModel.identityContext)
        }, for: .primaryActionTriggered)

        view.addSubview(composeButton)
    }

    func updateComposeButtonVisibility() {
        let isSearching = (visibleTabController as? ExploreViewController)?.isPresentingSearch ?? false
        let hideCompose = isTabBarHidden || isSearching

        if composeButton.isHidden != hideCompose {
            composeButton.isHidden = hideCompose
        }

        if !hideCompose, view.subviews.last !== composeButton {
            view.bringSubviewToFront(composeButton)
        }
    }

    static func composeAccessibilityLabel(for statusWord: AppPreferences.StatusWord) -> String {
        switch statusWord {
        case .toot:
            return NSLocalizedString("compose-button.accessibility-label.toot", comment: "")
        case .post:
            return NSLocalizedString("compose-button.accessibility-label.post", comment: "")
        }
    }

    func secondaryNavigationHeader() -> UIBarButtonItem {
        let icon = UIImageView(image: UIImage(systemName: "text.bubble.fill"))
        icon.preferredSymbolConfiguration = .init(textStyle: .headline)
        icon.tintColor = .label

        let title = UILabel()
        title.text = NSLocalizedString("metatext", comment: "")
        title.font = .preferredFont(forTextStyle: .headline)
        title.adjustsFontForContentSizeCategory = true
        title.accessibilityTraits.insert(.header)

        let header = UIStackView(arrangedSubviews: [icon, title])
        header.alignment = .center
        header.spacing = .defaultSpacing
        header.isUserInteractionEnabled = false

        let item = UIBarButtonItem(customView: header)
        item.hidesSharedBackground = true

        return item
    }

    func presentSecondaryNavigation() {
        if let presentedViewController = presentedViewController {
            if presentedViewController.view.tag == Self.secondaryNavigationViewTag {
                return
            } else {
                dismiss(animated: true)
            }
        }

        let navigationController = UINavigationController()
        let secondaryNavigationView = SecondaryNavigationView(
            viewModel: viewModel,
            presentationWindow: { [weak self] in self?.viewIfLoaded?.window },
            push: { [weak navigationController] controller in
                navigationController?.pushViewController(controller, animated: true)
            })
            .environmentObject(rootViewModel)
        let hostingController = UIHostingController(rootView: secondaryNavigationView)

        hostingController.navigationItem.leftBarButtonItem = secondaryNavigationHeader()
        hostingController.navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak self] _ in self?.viewModel.presentingSecondaryNavigation = false })

        navigationController.setViewControllers([hostingController], animated: false)

        if UIDevice.current.userInterfaceIdiom == .phone {
            navigationController.modalPresentationStyle = .formSheet
            navigationController.preferredContentSize = CGSize(width: 440, height: 640)
        }

        navigationController.presentationController?.delegate = self
        navigationController.view.tag = Self.secondaryNavigationViewTag

        present(navigationController, animated: true)
    }

    func dismissSecondaryNavigation() {
        if presentedViewController?.view.tag == Self.secondaryNavigationViewTag {
            dismiss(animated: true)
        }
    }

    func presentNewStatus(newStatusViewModel: NewStatusViewModel) {
        if let presentedViewController = presentedViewController {
            if presentedViewController.view.tag == Self.newStatusViewTag {
                return
            } else {
                dismiss(animated: true)
            }
        }

        let newStatusViewController =  NewStatusViewController(viewModel: newStatusViewModel,
                                                               rootViewModel: rootViewModel)
        let navigationController = UINavigationController(rootViewController: newStatusViewController)

        if UIDevice.current.userInterfaceIdiom == .phone {
            navigationController.modalPresentationStyle = .overFullScreen
        } else {
            navigationController.isModalInPresentation = true
        }

        navigationController.view.tag = Self.newStatusViewTag

        present(navigationController, animated: true)
    }

    func dismissNewStatus() {
        if presentedViewController?.view.tag == Self.newStatusViewTag {
            dismiss(animated: true)
        }
    }
}

protocol ComposeClearanceAdjusting: AnyObject {
    func updateComposeClearance()
}
