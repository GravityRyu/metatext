// Copyright © 2021 Metabolist. All rights reserved.

import UIKit

final class CopyableLabel: UILabel {
    private lazy var editMenuInteraction = UIEditMenuInteraction(delegate: self)

    override init(frame: CGRect) {
        super.init(frame: frame)

        isUserInteractionEnabled = true
        addInteraction(editMenuInteraction)
        addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(showCopyMenu(sender:))))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeFirstResponder: Bool { true }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        action == #selector(UIResponderStandardEditActions.copy(_:))
    }

    override func copy(_ sender: Any?) {
        UIPasteboard.general.string = text
    }
}

extension CopyableLabel: UIEditMenuInteractionDelegate {
    func editMenuInteraction(
        _ interaction: UIEditMenuInteraction,
        targetRectFor configuration: UIEditMenuConfiguration
    ) -> CGRect {
        bounds
    }
}

private extension CopyableLabel {
    @objc func showCopyMenu(sender: UILongPressGestureRecognizer) {
        guard sender.state == .began, becomeFirstResponder() else { return }
        let configuration = UIEditMenuConfiguration(identifier: nil, sourcePoint: sender.location(in: self))
        editMenuInteraction.presentEditMenu(with: configuration)
    }
}
