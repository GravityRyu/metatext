// Copyright © 2021 Metabolist. All rights reserved.

import UIKit

extension UIButton {
    static func prominentCapsule() -> UIButton {
        var configuration = Configuration.prominentGlass()
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = .link
        configuration.titleLineBreakMode = .byWordWrapping
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .preferredFont(forTextStyle: .headline)
            return attributes
        }

        let button = UIButton(configuration: configuration)
        button.titleLabel?.adjustsFontForContentSizeCategory = true

        return button
    }
}
