// Copyright © 2020 Metabolist. All rights reserved.

import Mastodon
import SwiftUI
import UIKit

final class TagView: UIView {
    private let nameLabel = UILabel()
    private let accountsLabel = UILabel()
    private let usesLabel = UILabel()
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
        let stackView = UIStackView()

        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.spacing = .defaultSpacing

        let verticalStackView = UIStackView()

        stackView.addArrangedSubview(verticalStackView)
        verticalStackView.axis = .vertical
        verticalStackView.spacing = .compactSpacing

        verticalStackView.addArrangedSubview(nameLabel)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.font = .preferredFont(forTextStyle: .headline)

        verticalStackView.addArrangedSubview(accountsLabel)
        accountsLabel.adjustsFontForContentSizeCategory = true
        accountsLabel.font = .preferredFont(forTextStyle: .subheadline)
        accountsLabel.textColor = .secondaryLabel

        stackView.addArrangedSubview(UIView())

        stackView.addArrangedSubview(usesLabel)
        usesLabel.adjustsFontForContentSizeCategory = true
        usesLabel.font = .preferredFont(forTextStyle: .largeTitle)
        usesLabel.setContentHuggingPriority(.required, for: .vertical)

        stackView.addArrangedSubview(lineChartView)

        let chartAspectRatio = lineChartView.widthAnchor.constraint(equalTo: lineChartView.heightAnchor, multiplier: 16 / 9)
        chartAspectRatio.priority = .justBelowMax

        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: readableContentGuide.leadingAnchor),
            stackView.topAnchor.constraint(equalTo: readableContentGuide.topAnchor),
            stackView.trailingAnchor.constraint(equalTo: readableContentGuide.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: readableContentGuide.bottomAnchor),
            lineChartView.heightAnchor.constraint(equalTo: usesLabel.heightAnchor),
            chartAspectRatio
        ])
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
