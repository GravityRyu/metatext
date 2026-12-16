// Copyright © 2020 Metabolist. All rights reserved.

import Combine
import Mastodon
import UIKit
import ViewModels

final class AccountFieldView: UIView {
    let nameLabel = AnimatedAttachmentLabel()
    let valueTextView = TouchFallthroughTextView()
    let checkButton = UIButton()

    private let columns = UIStackView()
    private var nameWidthConstraint: NSLayoutConstraint?
    private var valueLeadingConstraint: NSLayoutConstraint?
    private var cancellables = Set<AnyCancellable>()

    // swiftlint:disable:next function_body_length
    init(name: String,
         value: NSAttributedString,
         verifiedAt: Date?,
         emojis: [Emoji],
         identityContext: IdentityContext) {
        super.init(frame: .zero)

        NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)
            .sink { [weak self] _ in self?.configureUserInteractionEnabledForAccessibility() }
            .store(in: &cancellables)

        backgroundColor = ContentCardStyle.background

        addSubview(columns)
        columns.translatesAutoresizingMaskIntoConstraints = false
        columns.spacing = .hairline
        columns.backgroundColor = .separator

        let nameBackgroundView = UIView()

        columns.addArrangedSubview(nameBackgroundView)
        nameBackgroundView.backgroundColor = ContentCardStyle.background

        let valueBackgroundView = UIView()

        columns.addArrangedSubview(valueBackgroundView)
        valueBackgroundView.backgroundColor = ContentCardStyle.background

        nameBackgroundView.addSubview(nameLabel)
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.numberOfLines = 0
        nameLabel.lineBreakMode = .byWordWrapping
        nameLabel.font = .preferredFont(forTextStyle: .subheadline, compatibleWith: traitCollection)
        nameLabel.textAlignment = .natural
        nameLabel.textColor = .secondaryLabel

        let mutableName = NSMutableAttributedString(string: name)

        mutableName.insert(emojis: emojis, view: nameLabel, identityContext: identityContext)
        mutableName.resizeAttachments(toLineHeight: nameLabel.font.lineHeight)
        nameLabel.attributedText = mutableName

        let valueStackView = UIStackView(arrangedSubviews: [checkButton, valueTextView])
        valueBackgroundView.addSubview(valueStackView)
        valueStackView.translatesAutoresizingMaskIntoConstraints = false
        valueStackView.alignment = .center
        valueStackView.spacing = .compactSpacing
        valueTextView.backgroundColor = .clear
        valueTextView.textContainer.lineBreakMode = .byWordWrapping

        if verifiedAt != nil {
            valueTextView.linkTextAttributes = [
                .foregroundColor: UIColor.label,
                .underlineStyle: NSUnderlineStyle.single.rawValue]
        }

        let valueFont = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traitCollection)
        let mutableValue = NSMutableAttributedString(attributedString: value)
        let valueRange = NSRange(location: 0, length: mutableValue.length)

        mutableValue.removeAttribute(.font, range: valueRange)
        mutableValue.addAttributes(
            [.font: valueFont as Any,
             .foregroundColor: UIColor.label],
            range: valueRange)
        mutableValue.insert(emojis: emojis, view: valueTextView, identityContext: identityContext)
        mutableValue.resizeAttachments(toLineHeight: valueFont.lineHeight)

        valueTextView.attributedText = mutableValue
        valueTextView.textAlignment = .natural

        checkButton.setImage(
            UIImage(
                systemName: "checkmark",
                withConfiguration: UIImage.SymbolConfiguration(scale: .small)),
            for: .normal)

        checkButton.tintColor = .systemGreen
        checkButton.isHidden = verifiedAt == nil
        checkButton.showsMenuAsPrimaryAction = true
        checkButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        checkButton.setContentHuggingPriority(.required, for: .horizontal)

        if let verifiedAt = verifiedAt {
            checkButton.menu = UIMenu(
                title: String.localizedStringWithFormat(
                    NSLocalizedString("account.field.verified-%@", comment: ""),
                    Self.dateFormatter.string(from: verifiedAt)),
                options: .displayInline,
                children: [UIAction(title: NSLocalizedString("ok", comment: "")) { _ in }])
        }

        let nameWidth = nameBackgroundView.widthAnchor.constraint(equalTo: columns.widthAnchor, multiplier: 0.35)
        let valueLeading = valueStackView.leadingAnchor.constraint(
            equalTo: valueBackgroundView.leadingAnchor,
            constant: .defaultSpacing)
        nameWidthConstraint = nameWidth
        valueLeadingConstraint = valueLeading

        NSLayoutConstraint.activate([
            nameWidth,
            valueLeading,
            columns.leadingAnchor.constraint(equalTo: leadingAnchor),
            columns.trailingAnchor.constraint(equalTo: trailingAnchor),
            columns.topAnchor.constraint(equalTo: topAnchor),
            columns.bottomAnchor.constraint(equalTo: bottomAnchor),
            nameLabel.leadingAnchor.constraint(equalTo: nameBackgroundView.leadingAnchor),
            nameLabel.trailingAnchor.constraint(equalTo: nameBackgroundView.trailingAnchor, constant: -.defaultSpacing),
            nameLabel.topAnchor.constraint(
                greaterThanOrEqualTo: nameBackgroundView.topAnchor,
                constant: .defaultSpacing),
            nameLabel.centerYAnchor.constraint(equalTo: nameBackgroundView.centerYAnchor),
            valueStackView.trailingAnchor.constraint(equalTo: valueBackgroundView.trailingAnchor),
            valueStackView.topAnchor.constraint(
                greaterThanOrEqualTo: valueBackgroundView.topAnchor,
                constant: .defaultSpacing),
            valueStackView.centerYAnchor.constraint(equalTo: valueBackgroundView.centerYAnchor)
        ])

        let accessibilityAttributedLabel = NSMutableAttributedString(attributedString: mutableName)

        accessibilityAttributedLabel.appendWithSeparator(mutableValue)

        if let verifiedAt = verifiedAt {
            accessibilityAttributedLabel.appendWithSeparator(
                String.localizedStringWithFormat(
                    NSLocalizedString("account.field.verified-%@", comment: ""),
                    Self.dateFormatter.string(from: verifiedAt)))
        }

        isAccessibilityElement = true

        var accessibilityCustomActions = [UIAccessibilityCustomAction]()

        mutableValue.enumerateAttribute(
            .link,
            in: NSRange(location: 0, length: mutableValue.length),
            options: []) { attribute, range, _ in
            guard let url = attribute as? URL else { return }

            accessibilityCustomActions.append(
                UIAccessibilityCustomAction(
                    name: String.localizedStringWithFormat(
                        NSLocalizedString("accessibility.activate-link-%@", comment: ""),
                        mutableValue.attributedSubstring(from: range).string)) { [weak self] _ in
                    self?.valueTextView.activateLink(url) ?? false
                })
        }

        self.accessibilityAttributedLabel = accessibilityAttributedLabel
        self.accessibilityCustomActions = accessibilityCustomActions

        configureUserInteractionEnabledForAccessibility()

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: AccountFieldView, _) in
            view.updateFonts()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setStackedLayout(_ isStacked: Bool) {
        let axis: NSLayoutConstraint.Axis = isStacked ? .vertical : .horizontal
        guard columns.axis != axis else { return }

        nameWidthConstraint?.isActive = false
        columns.axis = axis
        nameWidthConstraint?.isActive = !isStacked
        valueLeadingConstraint?.constant = isStacked ? 0 : .defaultSpacing
    }
}

private extension AccountFieldView {
    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()

        formatter.dateStyle = .full

        return formatter
    }()

    func configureUserInteractionEnabledForAccessibility() {
        valueTextView.isUserInteractionEnabled = !UIAccessibility.isVoiceOverRunning
    }

    func updateFonts() {
        let nameFont = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traitCollection)
        nameLabel.font = nameFont
        if let name = nameLabel.attributedText?.mutableCopy() as? NSMutableAttributedString {
            name.resizeAttachments(toLineHeight: nameFont.lineHeight)
            nameLabel.attributedText = name
        }

        guard let value = valueTextView.attributedText?.mutableCopy() as? NSMutableAttributedString else { return }
        let valueFont = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traitCollection)
        value.addAttribute(.font, value: valueFont, range: NSRange(location: 0, length: value.length))
        value.resizeAttachments(toLineHeight: valueFont.lineHeight)
        valueTextView.attributedText = value
    }
}
