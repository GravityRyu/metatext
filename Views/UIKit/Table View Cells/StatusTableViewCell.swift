// Copyright © 2020 Metabolist. All rights reserved.

import UIKit
import ViewModels

final class StatusTableViewCell: ContentCardTableViewCell {
    var viewModel: StatusViewModel? {
        didSet { setNeedsUpdateConfiguration() }
    }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        guard let viewModel = viewModel else { return }

        let configuration = StatusContentConfiguration(viewModel: viewModel)
        contentConfiguration = configuration.updated(for: state)
        accessibilityElements = [contentView]
    }
}
