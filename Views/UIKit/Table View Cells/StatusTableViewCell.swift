// Copyright © 2020 Metabolist. All rights reserved.

import UIKit
import ViewModels

final class StatusTableViewCell: UITableViewCell {
    static let cardInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
    static let cardPageBackground = UIColor { traits in
        (traits.userInterfaceStyle == .dark ? UIColor.systemBackground : .systemGroupedBackground)
            .resolvedColor(with: traits)
    }

    static let cardBackground = UIColor { traits in
        let color: UIColor = traits.userInterfaceStyle == .dark
            ? .secondarySystemBackground
            : .secondarySystemGroupedBackground
        return color.resolvedColor(with: traits)
    }
    private static let selectedCardBackground = UIColor { traits in
        (traits.userInterfaceStyle == .dark ? UIColor.systemGray4 : .systemGray6).resolvedColor(with: traits)
    }

    var showsStatusCard = false
    var cardActionsLayout = StatusView.CardActionsLayout() {
        didSet {
            if oldValue != cardActionsLayout {
                (contentView as? StatusView)?.updateCardActionsLayout(cardActionsLayout)
            }
        }
    }
    var viewModel: StatusViewModel? {
        didSet { setNeedsUpdateConfiguration() }
    }
    private var hasCardBackground = false

    override func updateConfiguration(using state: UICellConfigurationState) {
        guard let viewModel = viewModel else { return }

        let configuration = StatusContentConfiguration(viewModel: viewModel, showsCard: showsStatusCard)
        contentConfiguration = configuration.updated(for: state)
        (contentView as? StatusView)?.updateCardActionsLayout(cardActionsLayout)
        accessibilityElements = [contentView]

        if configuration.showsCard {
            var card = UIBackgroundConfiguration.clear()
            card.backgroundInsets = Self.cardInsets
            card.cornerRadius = 17
            card.backgroundColor = state.isHighlighted || state.isSelected
                ? Self.selectedCardBackground
                : Self.cardBackground
            card.strokeColor = .separator
            card.strokeWidth = 1 / max(1, state.traitCollection.displayScale)
            backgroundConfiguration = card
        } else if hasCardBackground {
            backgroundConfiguration = nil
        }
        hasCardBackground = configuration.showsCard
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        if hasCardBackground || viewModel?.configuration.hasReplyFollowing == true {
            separatorInset.right = .greatestFiniteMagnitude
        } else {
            separatorInset.right = UIDevice.current.userInterfaceIdiom == .phone ? 0 : layoutMargins.right
        }

        separatorInset.left = UIDevice.current.userInterfaceIdiom == .phone ? 0 : layoutMargins.left
    }
}
