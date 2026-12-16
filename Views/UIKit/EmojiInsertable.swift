// Copyright © 2021 Metabolist. All rights reserved.

import UIKit

protocol EmojiInsertable: AnyObject {
    var emojiAttributedText: NSAttributedString? { get set }
}

extension EmojiInsertable {
    func restoreToken(for attachment: AnimatedTextAttachment) {
        guard let text = emojiAttributedText, text.length > 0 else { return }

        var replacementRange: NSRange?
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, range, stop in
            if let candidate = value as? AnimatedTextAttachment, candidate === attachment {
                replacementRange = range
                stop.pointee = true
            }
        }

        guard let range = replacementRange else { return }

        var attributes = text.attributes(at: range.location, effectiveRange: nil)
        attributes.removeValue(forKey: .attachment)
        let restored = NSMutableAttributedString(attributedString: text)
        restored.replaceCharacters(
            in: range,
            with: NSAttributedString(string: attachment.token, attributes: attributes))
        emojiAttributedText = restored
    }
}
