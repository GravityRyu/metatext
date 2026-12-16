// Copyright © 2020 Metabolist. All rights reserved.

import UIKit
import ViewModels

struct StatusContentConfiguration {
    let viewModel: StatusViewModel
    let showsCard: Bool

    init(viewModel: StatusViewModel, showsCard: Bool = false) {
        self.viewModel = viewModel
        self.showsCard = showsCard
            && Self.allowsCard(viewModel.configuration)
            && !viewModel.showReportSelectionToggle
    }

    static func allowsCard(_ configuration: CollectionItem.StatusConfiguration) -> Bool {
        !configuration.isContextParent && !configuration.isReplyInContext && !configuration.hasReplyFollowing
    }
}

extension StatusContentConfiguration: UIContentConfiguration {
    func makeContentView() -> UIView & UIContentView {
        StatusView(configuration: self)
    }

    func updated(for state: UIConfigurationState) -> StatusContentConfiguration {
        self
    }
}
