// Copyright © 2021 Metabolist. All rights reserved.

import UIKit

final class AnimatedAttachmentLabel: UILabel, EmojiInsertable {
    var emojiAttributedText: NSAttributedString? {
        get { attributedText }
        set { attributedText = newValue }
    }

    func updateFont(_ newFont: UIFont) {
        guard font != newFont else { return }

        font = newFont

        guard let text = attributedText,
              text.containsAttachments(in: NSRange(location: 0, length: text.length)) else { return }

        let resized = NSMutableAttributedString(attributedString: text)
        resized.resizeAttachments(toLineHeight: newFont.lineHeight)
        attributedText = resized
    }
}
