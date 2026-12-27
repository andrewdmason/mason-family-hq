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

/// Every kind of post, one's own recurring ones among them, all the same size.
struct TemplateBar: View {
    @Environment(AppModel.self) private var model

    private enum Choice: Hashable {
        case template(Template), recurring(QuestionKind)
    }

    /// The recurring posts come after the question, being questions too.
    private var choices: [Choice] {
        Template.allCases.flatMap { template in
            [.template(template)] + (template == .question ? model.store.recurring.map(Choice.recurring) : [])
        }
    }

    /// One row, until there are too many to fit in it.
    private var rows: [[Choice]] {
        let choices = choices
        let rowCount = (choices.count + 7) / 8
        let width = (choices.count + rowCount - 1) / rowCount
        return stride(from: 0, to: choices.count, by: width).map { Array(choices[$0..<min($0 + width, choices.count)]) }
    }

    var body: some View {
        let rows = rows
        VStack(spacing: 16) {
            ForEach(rows, id: \.self) { row in
                HStack(alignment: .top, spacing: 0) {
                    ForEach(row, id: \.self) { choice in
                        switch choice {
                        case .template(let template):
                            TemplateButton(
                                label: template.label, symbol: template.symbol, color: template.color,
                                isDue: template == .recap && model.store.recaps.contains(where: \.isDue)
                            ) {
                                model.start(template)
                            }
                        case .recurring(let kind):
                            TemplateButton(label: kind.label, symbol: kind.symbol, color: kind.color, isDue: kind.isDue) {
                                model.slip = .question(kind)
                            }
                        }
                    }
                    // A shorter last row keeps to the columns above it.
                    ForEach(row.count..<rows[0].count, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 18)
        .cardSurface(22)
    }
}

private struct TemplateButton: View {
    let label: String
    let symbol: String
    let color: Color
    var isDue = false
    let action: () -> Void
    @State private var isOver = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 9) {
                TemplateDot(symbol: symbol, color: color, size: 50)
                    .overlay(alignment: .topTrailing) {
                        if isDue {
                            DueDot()
                                .padding(2)
                                .background(Style.card, in: .circle)
                                .offset(x: 1, y: -1)
                        }
                    }
                    .shadow(color: color.opacity(isOver ? 0.45 : 0), radius: 10, y: 5)
                    .offset(y: isOver ? -4 : 0)
                Text(label)
                    .font(Style.serif(13.5, .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(isOver ? Style.ink : Style.ink.opacity(0.75))
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isOver = $0 }
        .animation(.spring(duration: 0.28, bounce: 0.45), value: isOver)
        .help(isDue ? "Due" : "")
        .accessibilityLabel(isDue ? "New \(label), due" : "New \(label)")
    }
}

/// Marks a recurring post that it's time for.
struct DueDot: View {
    var body: some View { Circle().fill(.red).frame(width: 11, height: 11) }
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
