// Copyright © 2020 Metabolist. All rights reserved.

import UIKit
import ViewModels

final class NotificationTableViewCell: ContentCardTableViewCell {
    var viewModel: NotificationViewModel?

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        guard let viewModel = viewModel else { return }

        contentConfiguration = NotificationContentConfiguration(viewModel: viewModel).updated(for: state)
        accessibilityElements = [contentView]
    }
}
