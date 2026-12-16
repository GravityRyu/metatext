// Copyright © 2021 Metabolist. All rights reserved.

import UIKit

class ContentCardTableViewCell: UITableViewCell {
    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        backgroundConfiguration = ContentCardStyle.configuration(for: state)
    }
}
