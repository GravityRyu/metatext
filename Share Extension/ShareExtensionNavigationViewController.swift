// Copyright © 2020 Metabolist. All rights reserved.

import AVKit
import Combine
import ServiceLayer
import SwiftUI
import ViewModels

@objc(ShareExtensionNavigationViewController)
class ShareExtensionNavigationViewController: UINavigationController {
    private lazy var environment = AppEnvironment.live(
        userNotificationCenter: .current(),
        reduceMotion: { UIAccessibility.isReduceMotionEnabled },
        autoplayVideos: { UIAccessibility.isVideoAutoplayEnabled })

    override func viewDidLoad() {
        super.viewDidLoad()

        guard AppEnvironment.usesSharedContainer else {
            setViewControllers([ShareErrorViewController(error: SharedStorageError())], animated: false)

            return
        }

        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        try? ImageCacheConfiguration(environment: environment).configure()

        let viewModel = ShareExtensionNavigationViewModel(environment: environment)
        let newStatusViewModel: NewStatusViewModel

        do {
            newStatusViewModel = try viewModel.newStatusViewModel(extensionContext: extensionContext)
        } catch {
            setViewControllers([ShareErrorViewController(error: error)], animated: false)

            return
        }

        setViewControllers(
            [NewStatusViewController(viewModel: newStatusViewModel, rootViewModel: nil)],
            animated: false)
    }
}

private struct SharedStorageError: LocalizedError {
    var errorDescription: String? {
        NSLocalizedString(
            "share-extension-error.shared-storage-unavailable",
            value: "Sharing to Metatext is unavailable because this extension can’t access the app’s shared storage.",
            comment: "")
    }
}
