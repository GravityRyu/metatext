// Copyright © 2021 Metabolist. All rights reserved.

import Combine
import UIKit
import ViewModels

final class CompositionPollView: UIView {
    private let viewModel: CompositionViewModel
    private let parentViewModel: NewStatusViewModel
    private let stackView = UIStackView()
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: CompositionViewModel, parentViewModel: NewStatusViewModel) {
        self.viewModel = viewModel
        self.parentViewModel = parentViewModel

        super.init(frame: .zero)

        initialSetup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private extension CompositionPollView {
    static let dateComponentsFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()

        formatter.unitsStyle = .full

        return formatter
    }()

    static func format(expiry: CompositionViewModel.PollExpiry) -> String? {
        dateComponentsFormatter.string(from: TimeInterval(expiry.rawValue))
    }

    var pollOptionViews: [CompositionPollOptionView] {
        stackView.arrangedSubviews.compactMap({ $0 as? CompositionPollOptionView })
    }

    // swiftlint:disable:next function_body_length
    func initialSetup() {
        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical
        stackView.spacing = .defaultSpacing

        let buttonsStackView = UIStackView()

        stackView.addArrangedSubview(buttonsStackView)
        buttonsStackView.distribution = .fillEqually

        var choiceConfiguration = UIButton.Configuration.plain()
        choiceConfiguration.image = UIImage(systemName: "plus")
        choiceConfiguration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(scale: .medium)
        choiceConfiguration.imagePadding = .defaultSpacing
        choiceConfiguration.titleLineBreakMode = .byWordWrapping
        choiceConfiguration.title = NSLocalizedString("compose.poll.add-choice", comment: "")

        let addChoiceButton = UIButton(
            configuration: choiceConfiguration,
            primaryAction: UIAction { [weak self] _ in self?.viewModel.addPollOption() })
        addChoiceButton.titleLabel?.adjustsFontForContentSizeCategory = true
        buttonsStackView.addArrangedSubview(addChoiceButton)

        var expiryConfiguration = choiceConfiguration
        expiryConfiguration.image = UIImage(systemName: "clock")
        expiryConfiguration.title = nil

        let expiresInButton = UIButton(configuration: expiryConfiguration)
        expiresInButton.titleLabel?.adjustsFontForContentSizeCategory = true
        buttonsStackView.addArrangedSubview(expiresInButton)
        expiresInButton.showsMenuAsPrimaryAction = true
        expiresInButton.menu = UIMenu(children: CompositionViewModel.PollExpiry.allCases.map { expiry in
            UIAction(title: Self.format(expiry: expiry) ?? "") { [weak self] _ in
                self?.viewModel.pollExpiresIn = expiry
            }
        })

        let switchStackView = UIStackView()

        switchStackView.spacing = .defaultSpacing

        stackView.addArrangedSubview(switchStackView)

        let allowMultipleLabel = UILabel()

        switchStackView.addArrangedSubview(allowMultipleLabel)
        allowMultipleLabel.adjustsFontForContentSizeCategory = true
        allowMultipleLabel.font = .preferredFont(forTextStyle: .callout)
        allowMultipleLabel.textColor = .secondaryLabel
        allowMultipleLabel.text = NSLocalizedString("compose.poll.allow-multiple-choices", comment: "")
        allowMultipleLabel.textAlignment = .right

        let allowMultipleSwitch = UISwitch()

        switchStackView.addArrangedSubview(allowMultipleSwitch)
        allowMultipleSwitch.addAction(
            UIAction { [weak self] _ in
                self?.viewModel.sensitive = allowMultipleSwitch.isOn
            },
            for: .valueChanged)

        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor),
            buttonsStackView.heightAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension)
        ])

        viewModel.$pollOptions.sink { [weak self] in
            guard let self = self else { return }

            addChoiceButton.isEnabled = $0.count < CompositionViewModel.maxPollOptionCount

            for (index, option) in $0.enumerated()
            where !self.pollOptionViews.contains(where: { $0.option === option }) {
                let optionView = CompositionPollOptionView(
                    viewModel: self.viewModel,
                    parentViewModel: self.parentViewModel,
                    option: option)

                optionView.textField.placeholder = String.localizedStringWithFormat(
                    NSLocalizedString("status.poll.option-%ld", comment: ""),
                    index + 1)
                self.stackView.insertArrangedSubview(optionView, at: index)
            }

            for (index, optionView) in self.pollOptionViews.enumerated() {
                optionView.removeButton.isHidden_stackViewSafe = index < CompositionViewModel.minPollOptionCount

                if !$0.contains(where: { $0 === optionView.option }) {
                    if optionView.textField.isFirstResponder {
                        if index > 0 {
                            self.pollOptionViews[index - 1].textField.becomeFirstResponder()
                        } else if self.pollOptionViews.count > index {
                            self.pollOptionViews[index + 1].textField.becomeFirstResponder()
                        }
                    }

                    optionView.removeFromSuperview()
                }
            }
        }
        .store(in: &cancellables)

        viewModel.$pollExpiresIn
            .sink { expiresInButton.configuration?.title = Self.format(expiry: $0) }
            .store(in: &cancellables)

        viewModel.$pollMultipleChoice
            .sink { allowMultipleSwitch.isEnabled = !$0 }
            .store(in: &cancellables)
    }
}
