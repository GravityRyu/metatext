// Copyright © 2021 Metabolist. All rights reserved.

import UIKit
import ViewModels

final class InstanceCollectionViewCell: ContentCardCollectionViewListCell {
    var viewModel: InstanceViewModel? {
        didSet {
            contentConfiguration = viewModel.map { InstanceContentConfiguration(viewModel: $0) }
        }
    }
}
