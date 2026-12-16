// Copyright © 2021 Metabolist. All rights reserved.

import Combine
import UIKit
import ViewModels

final class CompositionPollView: UIView {
    private let viewModel: CompositionViewModel
    private let parentViewModel: NewStatusViewModel
    private let stackView = UIStackView()
    private let buttonsStackView = UIStackView()
    private let switchStackView = UIStackView()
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

extension CompositionPollView {
    var isEditingOption: Bool {
        pollOptionViews.contains { $0.textField.isFirstResponder }
    }

    func focusFirstOption() {
        pollOptionViews.first?.textField.becomeFirstResponder()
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

    func initialSetup() {
        addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical
        stackView.spacing = .defaultSpacing

        stackView.addArrangedSubview(buttonsStackView)
        stackView.addArrangedSubview(switchStackView)
        configureButtons()
        configureMultipleChoice()
        updateLayout()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in
            view.updateLayout()
        }

        let bottom = stackView.bottomAnchor.constraint(equalTo: bottomAnchor)
        bottom.priority = .justBelowMax
        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottom
        ])
    }

    func configureButtons() {
        var choiceConfiguration = UIButton.Configuration.plain()
        choiceConfiguration.image = UIImage(systemName: "plus")
        choiceConfiguration.imagePadding = .compactSpacing
        choiceConfiguration.buttonSize = .small
        choiceConfiguration.titleLineBreakMode = .byWordWrapping
        choiceConfiguration.title = NSLocalizedString("compose.poll.add-choice", comment: "")

        let addChoiceButton = UIButton(
            configuration: choiceConfiguration,
            primaryAction: UIAction { [weak self] _ in self?.viewModel.addPollOption() })
        var expiryConfiguration = choiceConfiguration
        expiryConfiguration.image = UIImage(systemName: "clock")
        expiryConfiguration.title = nil

        let expiresInButton = UIButton(configuration: expiryConfiguration)
        expiresInButton.showsMenuAsPrimaryAction = true

        for button in [addChoiceButton, expiresInButton] {
            button.titleLabel?.adjustsFontForContentSizeCategory = true
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: .minimumButtonDimension).isActive = true
            buttonsStackView.addArrangedSubview(button)
        }

        viewModel.$pollOptions.sink { [weak self] options in
            addChoiceButton.isEnabled = options.count < CompositionViewModel.maxPollOptionCount
            self?.update(options: options)
        }
        .store(in: &cancellables)

        viewModel.$pollExpiresIn.sink { [weak self] selected in
            expiresInButton.configuration?.title = Self.format(expiry: selected)
            expiresInButton.menu = UIMenu(children: CompositionViewModel.PollExpiry.allCases.map { expiry in
                UIAction(title: Self.format(expiry: expiry) ?? "",
                         state: expiry == selected ? .on : .off) { [weak self] _ in
                    self?.viewModel.pollExpiresIn = expiry
                }
            })
        }
        .store(in: &cancellables)
    }

    func configureMultipleChoice() {
        let allowMultipleLabel = UILabel()
        let allowMultipleSwitch = UISwitch()

        switchStackView.spacing = .defaultSpacing
        switchStackView.addArrangedSubview(allowMultipleLabel)
        allowMultipleLabel.adjustsFontForContentSizeCategory = true
        allowMultipleLabel.font = .preferredFont(forTextStyle: .callout)
        allowMultipleLabel.textColor = .secondaryLabel
        allowMultipleLabel.text = NSLocalizedString("compose.poll.allow-multiple-choices", comment: "")
        allowMultipleLabel.numberOfLines = 0
        allowMultipleLabel.isAccessibilityElement = false

        switchStackView.addArrangedSubview(allowMultipleSwitch)
        allowMultipleSwitch.accessibilityLabel = allowMultipleLabel.text
        allowMultipleSwitch.addAction(
            UIAction { [weak self] action in
                guard let control = action.sender as? UISwitch else { return }

                self?.viewModel.pollMultipleChoice = control.isOn
            },
            for: .valueChanged)

        viewModel.$pollMultipleChoice
            .assign(to: \.isOn, on: allowMultipleSwitch)
            .store(in: &cancellables)
    }

    func updateLayout() {
        let accessibilityLayout = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        buttonsStackView.axis = accessibilityLayout ? .vertical : .horizontal
        buttonsStackView.distribution = accessibilityLayout ? .fill : .fillEqually
        switchStackView.axis = buttonsStackView.axis
        switchStackView.alignment = accessibilityLayout ? .leading : .center

        for case let button as UIButton in buttonsStackView.arrangedSubviews {
            button.configuration?.preferredSymbolConfigurationForImage = .inlineAction(compatibleWith: traitCollection)
        }
    }

    func update(options: [CompositionViewModel.PollOption]) {
        let previousViews = pollOptionViews

        for (index, optionView) in previousViews.enumerated()
        where !options.contains(where: { $0 === optionView.option }) {
            if optionView.textField.isFirstResponder {
                let neighbor = previousViews.prefix(index).last ?? previousViews.dropFirst(index + 1).first
                neighbor?.textField.becomeFirstResponder()
            }

            optionView.removeFromSuperview()
        }

        for (index, option) in options.enumerated()
        where !previousViews.contains(where: { $0.option === option }) {
            let optionView = CompositionPollOptionView(
                viewModel: viewModel,
                parentViewModel: parentViewModel,
                option: option)

            stackView.insertArrangedSubview(optionView, at: index)
        }

        for (index, optionView) in pollOptionViews.enumerated() {
            optionView.textField.placeholder = String.localizedStringWithFormat(
                NSLocalizedString("status.poll.option-%ld", comment: ""),
                index + 1)
            optionView.removeButton.isHidden_stackViewSafe = index < CompositionViewModel.minPollOptionCount
        }
    }
}
