// Copyright © 2020 Metabolist. All rights reserved.

import UIKit
import ViewModels

final class LoadMoreTableViewCell: ContentCardTableViewCell {
    var viewModel: LoadMoreViewModel? {
        didSet { setNeedsUpdateConfiguration() }
    }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        guard let viewModel = viewModel else { return }

        contentConfiguration = LoadMoreContentConfiguration(viewModel: viewModel)
        accessibilityElements = [contentView]
    }
}
