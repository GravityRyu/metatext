// Copyright © 2021 Metabolist. All rights reserved.

import UIKit
import ViewModels

final class TagCollectionViewCell: ContentCardCollectionViewListCell {
    var viewModel: TagViewModel? {
        didSet { setNeedsUpdateConfiguration() }
    }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        guard let viewModel = viewModel else { return }

        contentConfiguration = TagContentConfiguration(viewModel: viewModel).updated(for: state)
    }
}
