// Copyright © 2020 Metabolist. All rights reserved.

import Mastodon
import UIKit
import ViewModels

extension NSMutableAttributedString {
    func insert(emojis: [Emoji], view: UIView & EmojiInsertable, identityContext: IdentityContext) {
        let source = string
        let animate = identityContext.appPreferences.animateCustomEmojis

        for (range, emoji) in Emoji.matches(in: self, emojis: emojis).reversed() {
            let attachment = AnimatedTextAttachment(token: (source as NSString).substring(with: range), owner: view)
            replaceCharacters(in: range, with: "\u{FFFC}")
            addAttribute(.attachment, value: attachment, range: NSRange(location: range.location, length: 1))

            let primaryURL = animate ? emoji.url.url : emoji.staticUrl.url
            let alternateURL = animate ? emoji.staticUrl.url : emoji.url.url
            attachment.load(primaryURL: primaryURL, fallbackURL: alternateURL, animate: animate)
        }
    }

    func resizeAttachments(toLineHeight lineHeight: CGFloat) {
        enumerateAttribute(.attachment, in: NSRange(location: 0, length: length), options: []) { attribute, _, _ in
            guard let attachment = attribute as? NSTextAttachment else { return }

            attachment.bounds = CGRect(x: 0, y: lineHeight * -0.25, width: lineHeight, height: lineHeight)
        }
    }

    func appendWithSeparator(_ string: NSAttributedString) {
        append(.init(string: .separator))
        append(string)
    }

    func appendWithSeparator(_ string: String) {
        appendWithSeparator(.init(string: string))
    }
}
