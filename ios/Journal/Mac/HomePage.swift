import SwiftUI

/// The dashboard: every kind of post you can start, and under them what's been
/// written.
struct HomePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Page {
            VStack(spacing: 26) {
                TemplateBar()
                FeedList(feed: model.feed)
            }
            .frame(maxWidth: Style.feedWidth)
            .padding(.horizontal, 32)
            .padding(.top, 14)
            .padding(.bottom, 60)
        }
        // Each feed keeps its own place.
        .id(model.feed)
        .background { Style.paper.ignoresSafeArea() }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Feed", selection: $model.feed) {
                    ForEach(Feed.allCases, id: \.self) { feed in
                        Text(feed == .family && model.store.hasUnread ? "\(feed.title) •" : feed.title).tag(feed)
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
        }
    }
}

/// The kinds of post, side by side and all the same size.
struct TemplateBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                ForEach(Template.allCases) { template in
                    TemplateButton(template: template) { model.start(template) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 18)
            .cardSurface(22)
            // The recurring posts are templates too, of one's own.
            if !model.store.recurring.isEmpty {
                HStack(spacing: 8) {
                    ForEach(model.store.recurring) { kind in
                        Button { model.slip = .question(kind) } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "arrow.trianglehead.2.clockwise")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Template.question.color)
                                Text(kind.label)
                                if kind.isDue { Circle().fill(Template.photo.color).frame(width: 6, height: 6) }
                            }
                        }
                        .buttonStyle(ChipStyle())
                        .accessibilityLabel(kind.isDue ? "\(kind.label), due" : kind.label)
                    }
                }
            }
        }
    }
}

private struct TemplateButton: View {
    let template: Template
    let action: () -> Void
    @State private var isOver = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 9) {
                TemplateDot(template: template)
                    .shadow(color: template.color.opacity(isOver ? 0.45 : 0), radius: 10, y: 5)
                    .offset(y: isOver ? -4 : 0)
                Text(template.label)
                    .font(Style.serif(14, .medium))
                    .foregroundStyle(isOver ? Style.ink : Style.ink.opacity(0.75))
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isOver = $0 }
        .animation(.spring(duration: 0.28, bounce: 0.45), value: isOver)
        .accessibilityLabel("New \(template.menuTitle)")
    }
}

struct ChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Style.serif(13, .medium))
            .foregroundStyle(Style.ink.opacity(0.85))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Style.card.opacity(configuration.isPressed ? 0.5 : 1), in: .capsule)
            .overlay { Capsule().strokeBorder(Style.rule, lineWidth: 0.5) }
            .contentShape(.capsule)
    }
}

struct FeedList: View {
    let feed: Feed
    @Environment(AppModel.self) private var model

    var body: some View {
        if let posts = model.store.feeds[feed] {
            if posts.isEmpty {
                Text(feed == .family ? "Nothing shared with the family yet." : "Nothing written yet.")
                    .font(Style.serif(17).italic())
                    .foregroundStyle(Style.faint)
                    .padding(.top, 60)
            }
            LazyVStack(spacing: 22) {
                ForEach(posts) { post in PostCard(post: post) }
            }
        } else {
            ProgressView().controlSize(.small).padding(.top, 60)
        }
    }
}
