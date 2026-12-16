// Copyright © 2021 Metabolist. All rights reserved.

import SDWebImage
import UIKit

final class InstanceView: UIView {
    private let imageView = SDAnimatedImageView()
    private let titleLabel = UILabel()
    private let uriLabel = UILabel()
    private var thumbnailURL: URL?
    private var thumbnailLoadID: UUID?
    private var appliedConfigurationID: UUID?
    private var instanceConfiguration: InstanceContentConfiguration

    init(configuration: InstanceContentConfiguration) {
        instanceConfiguration = configuration

        super.init(frame: .zero)

        initialSetup()
        setupAccessibility()
        applyInstanceConfiguration()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension InstanceView: UIContentView {
    var configuration: UIContentConfiguration {
        get { instanceConfiguration }
        set {
            guard let instanceConfiguration = newValue as? InstanceContentConfiguration else { return }

            self.instanceConfiguration = instanceConfiguration

            applyInstanceConfiguration()
        }
    }
}

private extension InstanceView {
    func initialSetup() {
        let metadata = UIStackView(arrangedSubviews: [titleLabel, uriLabel])
        metadata.axis = .vertical
        metadata.spacing = .compactSpacing

        let thumbnail = UIView()
        thumbnail.backgroundColor = .tertiarySystemFill
        thumbnail.layer.cornerRadius = .defaultCornerRadius
        thumbnail.layer.cornerCurve = .continuous
        thumbnail.clipsToBounds = true

        let placeholder = UIImageView(image: UIImage(
            systemName: "server.rack",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18)))
        thumbnail.addSubview(placeholder)
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        placeholder.tintColor = .secondaryLabel
        thumbnail.addSubview(imageView)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFill

        let stackView = UIStackView(arrangedSubviews: [thumbnail, metadata])
        addSubview(stackView)
        directionalLayoutMargins = ContentCardStyle.margins
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.spacing = .defaultSpacing
        stackView.alignment = .center
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        titleLabel.numberOfLines = 0

        uriLabel.adjustsFontForContentSizeCategory = true
        uriLabel.font = .preferredFont(forTextStyle: .subheadline)
        uriLabel.numberOfLines = 0
        uriLabel.lineBreakMode = .byCharWrapping
        uriLabel.textColor = .secondaryLabel

        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            stackView.topAnchor.constraint(equalTo: layoutMarginsGuide.topAnchor),
            stackView.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: layoutMarginsGuide.bottomAnchor),
            thumbnail.heightAnchor.constraint(equalToConstant: ContentCardStyle.avatarDimension),
            thumbnail.widthAnchor.constraint(equalTo: thumbnail.heightAnchor, multiplier: 16 / 9),
            placeholder.centerXAnchor.constraint(equalTo: thumbnail.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: thumbnail.centerYAnchor),
            imageView.leadingAnchor.constraint(equalTo: thumbnail.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: thumbnail.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: thumbnail.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: thumbnail.bottomAnchor)
        ])
    }

    func applyInstanceConfiguration() {
        let viewModel = instanceConfiguration.viewModel

        imageView.autoPlayAnimatedImage = !UIAccessibility.isReduceMotionEnabled
        updateThumbnail(url: viewModel.instance.thumbnail?.url)

        titleLabel.text = viewModel.instance.title
        uriLabel.text = viewModel.instance.uri

        accessibilityLabel = viewModel.instance.title.appendingWithSeparator(viewModel.instance.uri)
    }

    func updateThumbnail(url: URL?) {
        let appliesNewConfiguration = appliedConfigurationID != instanceConfiguration.id
        appliedConfigurationID = instanceConfiguration.id

        let retriesFailedLoad = url != nil && thumbnailURL == url && appliesNewConfiguration
            && imageView.image == nil && thumbnailLoadID == nil
        guard thumbnailURL != url || retriesFailedLoad else { return }
        thumbnailURL = url

        guard let url else {
            thumbnailLoadID = nil
            imageView.sd_cancelCurrentImageLoad()
            imageView.image = nil
            return
        }

        let loadID = UUID()
        thumbnailLoadID = loadID
        let options: SDWebImageOptions = retriesFailedLoad ? [.retryFailed] : []
        imageView.sd_setImage(with: url, placeholderImage: nil, options: options) { [weak self] _, _, _, _ in
            guard let self, self.thumbnailLoadID == loadID else { return }
            self.thumbnailLoadID = nil
        }
    }

    func setupAccessibility() {
        isAccessibilityElement = true
    }
}
