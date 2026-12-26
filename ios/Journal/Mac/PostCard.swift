import SwiftUI

/// A post in the feed. Each kind looks like what it is: a photo is mostly the
/// photo, a quote mostly the words.
struct PostCard: View {
    let post: Post
    @Environment(AppModel.self) private var model
    @State private var isOver = false

    var body: some View {
        Button { model.open(post) } label: {
            VStack(alignment: .leading, spacing: 0) {
                if !post.photos.isEmpty {
                    Mosaic(photos: post.photos)
                } else if post.isMakingPhoto {
                    Drawing()
                }
                VStack(alignment: .leading, spacing: 10) {
                    PostHeader(post: post)
                    words
                    if !post.commenters.isEmpty {
                        Label("Comments from \(JournalText.names(post.commenters))", systemImage: "bubble.left")
                            .font(.system(size: 12))
                            .foregroundStyle(Style.faint)
                            .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .cardSurface()
            .contentShape(.rect(cornerRadius: 18))
            .offset(y: isOver ? -2 : 0)
        }
        .buttonStyle(.plain)
        .onHover { isOver = $0 }
        .animation(.easeOut(duration: 0.18), value: isOver)
        .contextMenu { PostMenu(post: post, entry: nil) }
    }

    @ViewBuilder
    private var words: some View {
        switch post.kind {
        case .standard:
            if let category = post.category { CategoryLabel(category) }
            if let title = post.title, !title.isEmpty { heading(title) }
            if let summary = post.summary {
                Text(summary).font(Style.serif(16)).lineSpacing(5).foregroundStyle(Style.ink.opacity(0.72))
            } else if post.isAwaitingSummary() {
                Text("Summing it up…").font(Style.serif(16).italic()).foregroundStyle(Style.faint)
            }
        case .quote:
            QuoteWords(post: post, size: 27)
        case .link:
            if let note = post.link?.note, !note.isEmpty {
                Text(note).font(Style.serif(18)).lineSpacing(5).foregroundStyle(Style.ink).padding(.bottom, 6)
            }
            LinkCard(post: post)
        case .recap:
            CategoryLabel("Chatbot recap", color: Template.recap.color)
            if let title = post.title { heading(title) }
            if let summary = post.summary {
                Text(summary).font(Style.serif(16)).lineSpacing(5).foregroundStyle(Style.ink.opacity(0.72))
            }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(Style.serif(27, .semibold)).foregroundStyle(Style.ink)
    }
}

/// The day, and in the Family feed whose it is.
struct PostHeader: View {
    let post: Post

    var body: some View {
        HStack(spacing: 9) {
            if let author = post.author {
                Initial(name: author)
                Text(author).font(.system(size: 13, weight: .semibold)).foregroundStyle(Style.ink)
            }
            Text(JournalText.day(post.date)).font(Style.serif(13)).foregroundStyle(Style.faint)
            if post.isOpen {
                Text("Draft")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Style.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Style.accent.opacity(0.12), in: .capsule)
            }
            Spacer(minLength: 0)
            if post.isUnread {
                Circle().fill(Template.photo.color).frame(width: 8, height: 8).accessibilityLabel("Unread")
            }
        }
    }
}

struct CategoryLabel: View {
    let text: String
    var color: Color

    init(_ text: String, color: Color = Template.question.color) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(1.1)
            .foregroundStyle(color)
    }
}

struct QuoteWords: View {
    let post: Post
    var size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "quote.opening")
                .font(.system(size: size * 0.85, weight: .bold))
                .foregroundStyle(Template.quote.color)
                .padding(.top, 4)
                .accessibilityHidden(true)
            Text(post.quote ?? "")
                .font(Style.serif(size).italic())
                .lineSpacing(size * 0.22)
                .foregroundStyle(Style.ink)
            if let attribution = post.attribution, !attribution.isEmpty {
                Text(attribution).font(Style.serif(15)).foregroundStyle(Style.faint)
            }
        }
    }
}

/// The page a link goes to, as its picture and its title.
struct LinkCard: View {
    let post: Post
    /// On the post's own page it opens the link; in the feed the card opens the post.
    var opens = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let link = post.link {
            if opens, let url = URL(string: link.url) {
                Button { openURL(url) } label: { card(link) }
                    .buttonStyle(.plain)
                    .help(link.url)
            } else {
                card(link)
            }
        }
    }

    private func card(_ link: Post.Link) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let image = link.imageUrl {
                Picture(address: image)
                    .frame(height: link.embed == "youtube" ? 306 : 220)
                    .overlay { if link.embed == "youtube" { PlayMark() } }
            }
            VStack(alignment: .leading, spacing: 6) {
                CategoryLabel(link.siteName ?? link.host, color: Template.link.color)
                if let title = post.title {
                    Text(title).font(Style.serif(19, .semibold)).foregroundStyle(Style.ink).lineLimit(3)
                }
                if let description = link.description {
                    Text(description)
                        .font(Style.serif(14)).lineSpacing(4)
                        .foregroundStyle(Style.ink.opacity(0.7))
                        // A post on X is its own words, not a taste of a page.
                        .lineLimit(link.embed == "x" ? 14 : 3)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Style.paper)
        .clipShape(.rect(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Style.rule, lineWidth: 1) }
        .contentShape(.rect(cornerRadius: 12))
    }
}

/// Where a drawing will be, while it's being made.
struct Drawing: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "paintbrush.pointed.fill").symbolEffect(.pulse)
            Text("Drawing a picture…").font(Style.serif(15).italic())
        }
        .foregroundStyle(Style.faint)
        .frame(maxWidth: .infinity)
        .frame(height: 180)
        .background(Style.ink.opacity(0.04))
    }
}

/// What can be done to a post, from its page or its card.
struct PostMenu: View {
    let post: Post
    /// The whole post, when it's open.
    let entry: Entry?
    var attach: (() -> Void)?
    @Environment(AppModel.self) private var model

    var body: some View {
        if post.isMine {
            if !post.isOpen, post.kind != .recap || entry != nil {
                Button("Edit", systemImage: "pencil") { model.edit(post, entry) }
            }
            Button(
                post.visibility == .family ? "Make Personal" : "Share with Family",
                systemImage: post.visibility == .family ? "lock" : "person.2"
            ) {
                let audience: Audience = post.visibility == .family ? .personal : .family
                Task { await model.store.make(.visibility(post.id, audience)) }
            }
        }
        if post.isMine || entry?.canManagePhotos == true {
            if let attach { Button("Add Photos…", systemImage: "photo.badge.plus", action: attach) }
            if !post.isOpen {
                Button("Draw a Picture", systemImage: "paintbrush.pointed") { Task { await model.store.draw(post.id) } }
                    .disabled(post.isMakingPhoto)
            }
        }
        if post.isMine {
            Divider()
            Button("Delete…", systemImage: "trash", role: .destructive) { model.deleting = post }
        }
    }
}
