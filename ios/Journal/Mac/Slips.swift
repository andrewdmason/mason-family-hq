import SwiftUI

/// The posts done in one go, on a slip of paper over the feed.
struct SlipSheet: View {
    let slip: Slip

    var body: some View {
        Group {
            switch slip {
            case .quote(let post, let words, let attribution): QuoteSlip(post: post, pasted: words, attribution: attribution)
            case .link(let post, let url): LinkSlip(post: post, pasted: url)
            case .newRecap: NewRecapSlip()
            case .recap(let entry): RecapSlip(entry: entry)
            case .question(let kind): QuestionSlip(kind: kind)
            }
        }
        .background(Style.paper)
    }
}

/// The slip itself: its kind at the top, who it's for and Post at the foot.
struct SlipPage<Content: View>: View {
    let template: Template
    var title: String?
    var symbol: String?
    /// The post being changed, or nil for a new one.
    var changing: Post?
    let canPost: Bool
    /// Makes the change from who it's for.
    let change: (Audience) -> Change
    @ViewBuilder var content: Content
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var audience: Audience?
    @State private var isPosting = false
    @State private var problem: String?

    private var chosen: Audience { audience ?? model.feed.audience }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                TemplateDot(symbol: symbol ?? template.symbol, color: template.color, size: 30)
                Text(title ?? template.label).font(Style.serif(17, .semibold)).foregroundStyle(Style.ink)
            }
            content.padding(.vertical, 26)
            if let problem {
                Text(problem).font(.system(size: 13, weight: .medium)).foregroundStyle(Template.photo.color).padding(.bottom, 14)
            }
            HStack(spacing: 6) {
                if changing == nil { AudiencePicker(audience: chosen) { audience = $0 } }
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(QuietStyle())
                    .keyboardShortcut(.cancelAction)
                Button(changing == nil ? (isPosting ? "Posting…" : "Post") : "Save", action: post)
                    .buttonStyle(PillStyle(color: template.color))
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!canPost || isPosting)
            }
        }
        .padding(26)
        .frame(width: 560)
        .interactiveDismissDisabled(canPost)
    }

    private func post() {
        isPosting = true
        problem = nil
        Task {
            do {
                try await model.store.backend.send(change(chosen))
                if changing == nil { model.feed = chosen == .family ? .family : .journal }
                dismiss()
                await model.store.refresh()
            } catch {
                problem = error.localizedDescription
            }
            isPosting = false
        }
    }
}

struct QuoteSlip: View {
    let post: Post?
    @State private var quote: String
    @State private var attribution: String

    init(post: Post?, pasted: String = "", attribution: String = "") {
        self.post = post
        _quote = State(initialValue: post?.quote ?? pasted)
        _attribution = State(initialValue: post?.attribution ?? attribution)
    }

    var body: some View {
        SlipPage(template: .quote, changing: post, canPost: !quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
            post.map { .editQuote($0.id, quote, attribution: attribution) } ?? .postQuote(quote, attribution: attribution, $0)
        } content: {
            VStack(alignment: .leading, spacing: 18) {
                PaperField(prompt: "What was said", text: $quote, font: Style.serif(27).italic())
                    .lineSpacing(6)
                    .lineLimit(2...12)
                PaperField(prompt: "Who said it, or where", text: $attribution, font: Style.serif(16), color: Style.ink.opacity(0.7))
            }
        }
    }
}

struct LinkSlip: View {
    let post: Post?
    @State private var url: String
    @State private var note: String
    /// A pasted link is done; what's left is saying something about it.
    @FocusState private var isOnNote: Bool

    init(post: Post?, pasted: String = "") {
        self.post = post
        _url = State(initialValue: post?.link?.url ?? pasted)
        _note = State(initialValue: post?.link?.note ?? "")
    }

    var body: some View {
        SlipPage(template: .link, changing: post, canPost: JournalText.link(url) != nil) {
            post.map { .editLink($0.id, url, note: note) } ?? .postLink(url, note: note, $0)
        } content: {
            VStack(alignment: .leading, spacing: 18) {
                PaperField(prompt: "Paste a link", text: $url, font: Style.serif(22, .medium), color: Template.link.color)
                    .lineLimit(1...3)
                PaperField(prompt: "Say something about it", text: $note, font: Style.serif(17))
                    .lineSpacing(5)
                    .lineLimit(3...10)
                    .focused($isOnNote)
            }
            .onAppear { if post == nil, !url.isEmpty { isOnNote = true } }
        }
    }
}

/// The kinds of recap, then the slip for the one that's picked.
struct NewRecapSlip: View {
    private enum Pick { case own(QuestionKind), chatbot }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pick: Pick?

    var body: some View {
        switch pick {
        case .own(let kind): QuestionSlip(kind: kind)
        case .chatbot: RecapSlip(entry: nil)
        case nil: choices
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                TemplateDot(template: .recap, size: 30)
                Text("Recap").font(Style.serif(17, .semibold)).foregroundStyle(Style.ink)
            }
            VStack(spacing: 12) {
                ForEach(model.store.recaps) { kind in
                    RecapRow(label: kind.label, symbol: kind.symbol, color: kind.color, isDue: kind.isDue) { pick = .own(kind) }
                }
                RecapRow(label: "Chatbot recap", symbol: "sparkles", color: Template.recap.color) { pick = .chatbot }
            }
            .padding(.vertical, 22)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(QuietStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(26)
        .frame(width: 420)
    }
}

private struct RecapRow: View {
    let label: String
    let symbol: String
    let color: Color
    var isDue = false
    let action: () -> Void
    @State private var isOver = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                TemplateDot(symbol: symbol, color: color, size: 40)
                Text(label).font(Style.serif(18, .medium)).foregroundStyle(Style.ink)
                Spacer()
                if isDue { DueDot().help("Due") }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .cardSurface(14)
            .offset(y: isOver ? -2 : 0)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isOver = $0 }
        .animation(.spring(duration: 0.28, bounce: 0.45), value: isOver)
        .accessibilityLabel(isDue ? "\(label), due" : label)
    }
}

struct RecapSlip: View {
    let entry: Entry?
    @State private var title: String
    @State private var text: String

    init(entry: Entry?) {
        self.entry = entry
        _title = State(initialValue: entry?.post.title ?? JournalText.recapTitle())
        _text = State(initialValue: entry?.recap ?? "")
    }

    var body: some View {
        SlipPage(
            template: .recap, title: "Chatbot recap", symbol: "sparkles", changing: entry?.post,
            canPost: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ) {
            entry.map { .editRecap($0.post.id, title: title, body: text) } ?? .postRecap(title: title, body: text, $0)
        } content: {
            VStack(alignment: .leading, spacing: 16) {
                PaperField(prompt: "Title", text: $title, font: Style.serif(26, .semibold))
                Page { WritingText(text: $text, prompt: "Paste the recap", size: 16, takesFocus: true) }
                    .frame(height: 300)
            }
        }
    }
}

/// Questions to choose from. Picking one starts the post.
struct QuestionSlip: View {
    let kind: QuestionKind?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var offer: QuestionOffer?
    @State private var isLoading = true
    @State private var picked: Question?
    @State private var problem: String?

    init(kind: QuestionKind?, offer: QuestionOffer? = nil) {
        self.kind = kind
        _offer = State(initialValue: offer)
        _isLoading = State(initialValue: offer == nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                if let kind {
                    TemplateDot(symbol: kind.symbol, color: kind.color, size: 30)
                } else {
                    TemplateDot(template: .question, size: 30)
                }
                Text(kind?.label ?? "Pick a question").font(Style.serif(17, .semibold)).foregroundStyle(Style.ink)
            }
            VStack(spacing: 12) {
                if isLoading {
                    ForEach(0..<3, id: \.self) { _ in Waiting() }
                } else {
                    ForEach(offer?.questions ?? []) { question in
                        QuestionCard(question: question, isPicked: picked == question) { pick(question) }
                            .disabled(picked != nil)
                    }
                }
            }
            .padding(.vertical, 22)
            if let problem {
                Text(problem).font(.system(size: 13, weight: .medium)).foregroundStyle(Template.photo.color).padding(.bottom, 14)
            }
            HStack(spacing: 6) {
                Menu {
                    Button("Anything") { ask(kind: nil, audience: nil) }
                    Section("Who it’s for") {
                        ForEach(Audience.allCases, id: \.self) { audience in
                            Button(audience.label, systemImage: audience.symbol) { ask(kind: offer?.kind, audience: audience) }
                        }
                    }
                    Section("What it’s about") {
                        ForEach(model.store.kinds) { kind in
                            Button(kind.label) { ask(kind: kind.name, audience: offer?.audience) }
                        }
                    }
                } label: {
                    Label("Ask about…", systemImage: "slider.horizontal.3")
                }
                .menuStyle(.button)
                .buttonStyle(QuietStyle())
                .fixedSize()
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(QuietStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Different questions") { ask(kind: offer?.kind ?? kind?.name, audience: offer?.audience) }
                    .buttonStyle(PillStyle(color: Template.question.color))
            }
            .disabled(isLoading || picked != nil)
        }
        .padding(26)
        .frame(width: 600)
        .task { if offer == nil { await open() } }
    }

    /// The set that was here before if there is one, else new ones.
    private func open() async {
        let audience: Audience? = model.feed == .family ? .family : nil
        await load {
            guard let id = try await model.store.backend.send(.startQuestion) else {
                throw JournalProblem.refused("The questions couldn’t be written. Try again.")
            }
            if let last = model.offer, last.entryID == id, kind == nil || last.kind == kind?.name { return last }
            let questions = kind == nil && audience == nil
                ? try await model.store.backend.questions(on: id)
                : try await model.store.backend.otherQuestions(on: id, kind: kind?.name, audience: audience)
            return QuestionOffer(entryID: id, kind: kind?.name, audience: audience, questions: questions)
        }
    }

    private func ask(kind: String?, audience: Audience?) {
        guard let offer else {
            Task { await open() }
            return
        }
        Task {
            await load {
                QuestionOffer(
                    entryID: offer.entryID, kind: kind, audience: audience,
                    questions: try await model.store.backend.otherQuestions(on: offer.entryID, kind: kind, audience: audience))
            }
        }
    }

    private func load(_ get: () async throws -> QuestionOffer) async {
        isLoading = true
        problem = nil
        do {
            let offer = try await get()
            self.offer = offer
            model.offer = offer
        } catch is CancellationError {
        } catch {
            problem = error.localizedDescription
        }
        isLoading = false
    }

    private func pick(_ question: Question) {
        guard let offer else { return }
        picked = question
        Task {
            do {
                try await model.answer(question, on: offer.entryID)
            } catch {
                problem = error.localizedDescription
                picked = nil
            }
        }
    }

    private struct Waiting: View {
        @State private var isDim = false

        var body: some View {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Style.ink.opacity(isDim ? 0.03 : 0.07))
                .frame(height: 104)
                .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { isDim = true } }
                .accessibilityLabel("Writing questions")
        }
    }
}

private struct QuestionCard: View {
    let question: Question
    let isPicked: Bool
    let action: () -> Void
    @State private var isOver = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    if let category = question.category { CategoryLabel(category) }
                    Spacer()
                    if isPicked {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: question.visibility.symbol)
                            .font(.system(size: 11))
                            .foregroundStyle(Style.faint)
                            .help(question.visibility.label)
                            .accessibilityLabel(question.visibility.label)
                    }
                }
                Text(question.text)
                    .font(Style.serif(18))
                    .lineSpacing(5)
                    .foregroundStyle(Style.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Style.card, in: .rect(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isOver || isPicked ? Template.question.color.opacity(0.6) : Style.rule, lineWidth: isOver || isPicked ? 1.5 : 0.5)
            }
            .contentShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .onHover { isOver = $0 }
        .animation(.easeOut(duration: 0.12), value: isOver)
    }
}
