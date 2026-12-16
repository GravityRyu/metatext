// Copyright © 2020 Metabolist. All rights reserved.

import Mastodon
import SwiftUI
import UIKit

final class TagView: UIView {
    private let nameLabel = UILabel()
    private let accountsLabel = UILabel()
    private let usesLabel = UILabel()
    private let stackView = UIStackView()
    private let usageStackView = UIStackView()
    private let usageSpacer = UIView()
    private let lineChartView = UIHostingConfiguration { TagUsageChart(values: []) }
        .margins(.all, 0)
        .makeContentView()
    private var tagConfiguration: TagContentConfiguration

    init(configuration: TagContentConfiguration) {
        tagConfiguration = configuration

        super.init(frame: .zero)

        initialSetup()
        setupAccessibility()
        applyTagConfiguration()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension TagView {
    static func estimatedHeight(width: CGFloat, tag: Tag) -> CGFloat {
        UITableView.automaticDimension
    }
}

extension TagView: UIContentView {
    var configuration: UIContentConfiguration {
        get { tagConfiguration }
        set {
            guard let tagConfiguration = newValue as? TagContentConfiguration else { return }

            self.tagConfiguration = tagConfiguration

            applyTagConfiguration()
        }
    }
}

private extension TagView {
    func initialSetup() {
        addSubview(stackView)
        directionalLayoutMargins = ContentCardStyle.margins
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.spacing = .defaultSpacing

        let verticalStackView = UIStackView()

        stackView.addArrangedSubview(verticalStackView)
        verticalStackView.axis = .vertical
        verticalStackView.spacing = .compactSpacing

        verticalStackView.addArrangedSubview(nameLabel)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.font = .preferredFont(forTextStyle: .headline)
        nameLabel.numberOfLines = 0
        nameLabel.lineBreakMode = .byCharWrapping

        verticalStackView.addArrangedSubview(accountsLabel)
        accountsLabel.adjustsFontForContentSizeCategory = true
        accountsLabel.font = .preferredFont(forTextStyle: .subheadline)
        accountsLabel.textColor = .secondaryLabel
        accountsLabel.numberOfLines = 0

        stackView.addArrangedSubview(usageStackView)
        usageStackView.spacing = .defaultSpacing
        usageStackView.alignment = .center
        usageStackView.addArrangedSubview(usesLabel)
        usesLabel.adjustsFontForContentSizeCategory = true
        usesLabel.font = .preferredFont(forTextStyle: .title2)
        usesLabel.setContentHuggingPriority(.required, for: .horizontal)
        usesLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        usageStackView.addArrangedSubview(lineChartView)
        usageStackView.addArrangedSubview(usageSpacer)

        let chartAspectRatio = lineChartView.widthAnchor.constraint(
            equalTo: lineChartView.heightAnchor, multiplier: 16 / 9)
        chartAspectRatio.priority = .justBelowMax
        let chartHeight = lineChartView.heightAnchor.constraint(equalToConstant: 28)
        chartHeight.priority = .justBelowMax

        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            stackView.topAnchor.constraint(equalTo: layoutMarginsGuide.topAnchor),
            stackView.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: layoutMarginsGuide.bottomAnchor),
            chartHeight,
            chartAspectRatio
        ])

        updateLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in
            view.updateLayout()
        }
    }

    func updateLayout() {
        let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        stackView.axis = isAccessibilitySize ? .vertical : .horizontal
        stackView.alignment = isAccessibilitySize ? .fill : .center
        usageSpacer.isHidden = !isAccessibilitySize
    }

    func applyTagConfiguration() {
        let viewModel = tagConfiguration.viewModel
        var accessibilityLabel = viewModel.name

        nameLabel.text = viewModel.name

        if let accounts = viewModel.accounts {
            let accountsText = String.localizedStringWithFormat(
                NSLocalizedString("tag.people-talking-%ld", comment: ""),
                accounts)
            accountsLabel.text = accountsText
            accessibilityLabel.appendWithSeparator(accountsText)
            accountsLabel.isHidden = false
        } else {
            accountsLabel.isHidden = true
        }

        if let uses = viewModel.uses {
            usesLabel.text = String(uses)
            usesLabel.isHidden = false
            let accessibilityRecentUses = String.localizedStringWithFormat(
                NSLocalizedString("tag.accessibility-recent-uses-%ld", comment: ""),
                uses)
            accessibilityLabel.appendWithSeparator(accessibilityRecentUses)
        } else {
            usesLabel.isHidden = true
        }

        let usageHistory = Array(viewModel.usageHistory.reversed())

        lineChartView.isHidden = usageHistory.isEmpty
        usageStackView.isHidden = usesLabel.isHidden && lineChartView.isHidden
        if !usageHistory.isEmpty {
            lineChartView.configuration = UIHostingConfiguration { TagUsageChart(values: usageHistory) }
                .margins(.all, 0)
        }

        self.accessibilityLabel = accessibilityLabel

        switch viewModel.identityContext.appPreferences.statusWord {
        case .toot:
            accessibilityHint = NSLocalizedString("tag.accessibility-hint.toot", comment: "")
        case .post:
            accessibilityHint = NSLocalizedString("tag.accessibility-hint.post", comment: "")
        }
    }

    func setupAccessibility() {
        isAccessibilityElement = true
    }
}
