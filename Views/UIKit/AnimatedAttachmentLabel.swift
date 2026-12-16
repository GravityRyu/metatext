// Copyright © 2021 Metabolist. All rights reserved.

import UIKit

final class AnimatedAttachmentLabel: UILabel, EmojiInsertable {
    var emojiAttributedText: NSAttributedString? {
        get { attributedText }
        set { attributedText = newValue }
    }
}
