// Copyright © 2021 Metabolist. All rights reserved.

import UIKit

final class AnimatingLayoutManager: NSLayoutManager {
    func redraw(_ attachment: AnimatedTextAttachment, at index: Int) {
        guard let textStorage,
              index >= 0,
              index < textStorage.length,
              let currentAttachment = textStorage.attribute(
                .attachment, at: index, effectiveRange: nil) as? AnimatedTextAttachment,
              currentAttachment === attachment
        else { return }

        invalidateDisplay(forCharacterRange: NSRange(location: index, length: 1))
    }
}
