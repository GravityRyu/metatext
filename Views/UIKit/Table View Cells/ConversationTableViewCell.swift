// Copyright © 2020 Metabolist. All rights reserved.

import UIKit
import ViewModels

final class ConversationTableViewCell: ContentCardTableViewCell {
    var viewModel: ConversationViewModel?

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        guard let viewModel = viewModel else { return }

        contentConfiguration = ConversationContentConfiguration(viewModel: viewModel).updated(for: state)
        accessibilityElements = [contentView]
    }
}
