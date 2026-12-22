// Copyright © 2021 Metabolist. All rights reserved.

import SwiftUI
import ViewModels

struct SecondaryNavigationTitleView: View {
    static let avatarDimension: CGFloat = 56

    @ObservedObject var identityContext: IdentityContext

    var body: some View {
        let identity = identityContext.identity

        HStack(spacing: .defaultSpacing) {
            ProfileAvatar(identityContext: identityContext)
                .clipShape(Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: .compactSpacing) {
                if identity.account != nil {
                    DisplayName(identityContext: identityContext)
                    Text(verbatim: identity.handle)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                } else {
                    Text(verbatim: identity.handle)
                        .font(.headline)
                        .foregroundColor(.primary)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in Self.avatarDimension + .defaultSpacing }
    }
}

private struct ProfileAvatar: UIViewRepresentable {
    @ObservedObject var identityContext: IdentityContext

    func makeUIView(context: Context) -> AvatarImageView {
        let view = AvatarImageView()
        view.contentMode = .scaleAspectFill

        return view
    }

    func updateUIView(_ view: AvatarImageView, context: Context) {
        view.setAvatar(identityContext.identity.avatarRequest(
            animates: identityContext.appPreferences.animateAvatars == .everywhere))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AvatarImageView, context: Context) -> CGSize? {
        let dimension = SecondaryNavigationTitleView.avatarDimension

        return CGSize(width: dimension, height: dimension)
    }
}

private struct DisplayName: UIViewRepresentable {
    @ObservedObject var identityContext: IdentityContext

    func makeUIView(context: Context) -> AnimatedAttachmentLabel {
        let label = AnimatedAttachmentLabel()
        label.textColor = .label
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0

        return label
    }

    func updateUIView(_ label: AnimatedAttachmentLabel, context: Context) {
        guard let account = identityContext.identity.account else {
            label.attributedText = nil
            return
        }

        label.font = .preferredFont(forTextStyle: .headline, compatibleWith: label.traitCollection)

        let name = account.displayName.isEmpty ? account.username : account.displayName
        let text = NSMutableAttributedString(string: name)
        text.insert(emojis: account.emojis, view: label, identityContext: identityContext)
        text.resizeAttachments(toLineHeight: label.font.lineHeight)
        label.attributedText = text
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AnimatedAttachmentLabel, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }

        return uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
    }
}
