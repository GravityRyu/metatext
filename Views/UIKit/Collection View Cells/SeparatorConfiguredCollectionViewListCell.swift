// Copyright © 2021 Metabolist. All rights reserved.

import UIKit

class SeparatorConfiguredCollectionViewListCell: UICollectionViewListCell {
    private lazy var separatorConstraints = [
        separatorLayoutGuide.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
        separatorLayoutGuide.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor)
    ]

    override func updateConstraints() {
        if separatorConstraints.first?.isActive == false {
            NSLayoutConstraint.activate(separatorConstraints)
        }

        super.updateConstraints()
    }
}

class ContentCardCollectionViewListCell: UICollectionViewListCell {
    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        backgroundConfiguration = ContentCardStyle.configuration(for: state)
    }
}
