// Copyright © 2020 Metabolist. All rights reserved.

import SwiftUI
import ViewModels

struct SecondaryNavigationView: View {
    @ObservedObject var viewModel: NavigationViewModel
    var presentationWindow: () -> UIWindow? = { nil }
    let push: (UIViewController) -> Void
    @EnvironmentObject var rootViewModel: RootViewModel

    var body: some View {
        Form {
            Section {
                profile
                NavigationLink(
                    destination: IdentitiesView { .init(identityContext: viewModel.identityContext) }
                        .environmentObject(rootViewModel)) {
                    Label("secondary-navigation.accounts", systemImage: "rectangle.stack.person.crop")
                        .labelStyle(AccountLabelStyle())
                }
                if identity.instance != nil {
                    editProfile
                }
            }
            if hasTimelines {
                Section {
                    timelineRows
                }
            }
            Section {
                ViewThatFits(in: .horizontal) {
                    ShortcutRow {
                        shortcuts
                    }
                    .labelStyle(ShortcutLabelStyle())
                    VStack(spacing: .defaultSpacing) {
                        shortcuts
                    }
                }
                .buttonStyle(ShortcutButtonStyle())
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        .formStyle(.grouped)
    }
}

private extension SecondaryNavigationView {
    var identity: Identity { viewModel.identityContext.identity }
    var hasTimelines: Bool { identity.authenticated && !identity.pending }

    @ViewBuilder
    var profile: some View {
        let title = SecondaryNavigationTitleView(identityContext: viewModel.identityContext)
            .padding(.vertical, .compactSpacing)

        if let account = identity.account {
            Button {
                viewModel.navigateToProfile(id: account.id)
            } label: {
                HStack {
                    title
                    disclosure()
                }
            }
            .accessibilityLabel(Text("secondary-navigation.my-profile"))
            .accessibilityValue(
                Text(verbatim: [account.displayName, identity.handle]
                    .filter { !$0.isEmpty }
                    .joined(separator: ", ")))
        } else {
            title
        }
    }

    var editProfile: some View {
        Button {
            if let window = presentationWindow() {
                viewModel.navigateToEditProfile(presentationAnchor: window)
            }
        } label: {
            HStack {
                Label("secondary-navigation.edit-profile", systemImage: "pencil")
                    .labelStyle(AccountLabelStyle())
                Spacer()
                disclosure("arrow.up.forward")
            }
        }
    }

    func disclosure(_ symbol: String = "chevron.forward") -> some View {
        Image(systemName: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundColor(Color(uiColor: .tertiaryLabel))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    var timelineRows: some View {
        if let count = identity.account?.followRequestCount, count > 0 {
            Button {
                viewModel.navigateToFollowerRequests()
            } label: {
                HStack {
                    Label("follow-requests", systemImage: "person.badge.plus")
                        .labelStyle(AccountLabelStyle())
                    Spacer()
                    Text(verbatim: String(count)).foregroundColor(.secondary)
                    disclosure()
                }
            }
        }
        NavigationLink(
            destination: ListsView(viewModel: .init(identityContext: viewModel.identityContext))
                .environmentObject(rootViewModel)) {
            Label("secondary-navigation.lists", systemImage: "scroll")
                .labelStyle(AccountLabelStyle())
        }
        ForEach([Timeline.favorites, Timeline.bookmarks]) { timeline in
            Button {
                viewModel.navigate(timeline: timeline)
            } label: {
                HStack {
                    Label(timeline.title, systemImage: timeline.systemImageName)
                        .labelStyle(AccountLabelStyle())
                    Spacer()
                    disclosure()
                }
            }
        }
    }

    @ViewBuilder
    var shortcuts: some View {
        if identity.instance != nil {
            Button {
                if let window = presentationWindow() {
                    viewModel.navigateToAccountSettings(presentationAnchor: window)
                }
            } label: {
                Label("secondary-navigation.account-settings", systemImage: "person.crop.circle")
            }
        }
        Button {
            show(PreferencesView(viewModel: .init(identityContext: viewModel.identityContext)))
        } label: {
            Label("secondary-navigation.preferences", systemImage: "gearshape")
        }
        Button {
            show(AboutView(viewModel: viewModel))
        } label: {
            Label("about", systemImage: "info.circle")
        }
    }

    func show<Content: View>(_ content: Content) {
        push(UIHostingController(rootView: content.environmentObject(rootViewModel)))
    }
}

private struct AccountLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: .defaultSpacing) {
            configuration.icon
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: SecondaryNavigationTitleView.avatarDimension)
            configuration.title.foregroundColor(.primary)
        }
    }
}

private struct ShortcutLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: .compactSpacing) {
            configuration.icon.font(.body)
            configuration.title
                .font(.caption)
                .multilineTextAlignment(.center)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxHeight: .infinity)
    }
}

private struct ShortcutButtonStyle: ButtonStyle {
    // Match the corners of grouped form sections on iOS 27.
    private let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, .defaultSpacing)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 58)
            .foregroundStyle(Color.blue)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

// Report the widest label for every column so ViewThatFits can switch to stacked buttons.
private struct ShortcutRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }

        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let idealWidth = (sizes.map(\.width).max() ?? 0) * CGFloat(sizes.count)
            + CGFloat.defaultSpacing * CGFloat(sizes.count - 1)
        let proposedWidth = proposal.width ?? idealWidth
        let width = proposedWidth.isFinite ? max(idealWidth, proposedWidth) : idealWidth

        return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }

        let step = (bounds.width + .defaultSpacing) / CGFloat(subviews.count)
        let cell = ProposedViewSize(width: step - .defaultSpacing, height: bounds.height)

        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + CGFloat(index) * step, y: bounds.minY), proposal: cell)
        }
    }
}

#if DEBUG
import PreviewViewModels

struct SecondaryNavigationView_Previews: PreviewProvider {
    static var previews: some View {
        SecondaryNavigationView(viewModel: NavigationViewModel(identityContext: .preview, environment: .preview),
                                push: { _ in })
            .environmentObject(RootViewModel.preview)
    }
}
#endif
