import SwiftUI

/// The page a post is written on. It looks like the post will, so there's
/// nothing to preview.
struct WritingPage: View {
    @Bindable var writing: Writing
    @Environment(AppModel.self) private var model
    @State private var isAdding = false

    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 24) {
                if !writing.photos.isEmpty { WritingPhotos(writing: writing) }
                if let day = writing.offeredDay { DayOffer(day: day, answer: writing.answerDay) }
                PaperField(prompt: "Title", text: $writing.title, font: Style.serif(38, .semibold))
                ForEach(writing.passages) { passage in
                    if passage.isQuestion {
                        QuestionWords(passage.text)
                        if passage.id == writing.passages.last?.id { questionButtons }
                    } else {
                        PostText(passage.text)
                    }
                }
                if let incoming = writing.incoming {
                    if incoming.isEmpty {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Template.question.color)
                            .symbolEffect(.variableColor.iterative)
                            .accessibilityLabel("Thinking of a question")
                    } else {
                        QuestionWords(incoming)
                    }
                }
                WritingText(
                    text: $writing.draft, prompt: writing.isAsked ? "Answer" : "Write something", takesFocus: true,
                    onPictures: { files in Task { await model.add(files, to: writing) } })
                if writing.isInterviewing {
                    Button("Send") { Task { await writing.send() } }
                        .buttonStyle(PillStyle(color: Template.question.color))
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!writing.canSend)
                        .help("Send this and get another question (⌘↩)")
                }
                if let problem = writing.problem {
                    Label(problem, systemImage: "exclamationmark.circle.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Template.photo.color)
                }
            }
            .frame(maxWidth: Style.pageWidth, alignment: .leading)
            .padding(.horizontal, 48)
            .padding(.top, 24)
            .padding(.bottom, 120)
        }
        .background { Style.paper.ignoresSafeArea() }
        .toolbar { tools }
        .fileImporter(isPresented: $isAdding, allowedContentTypes: MediaFile.types, allowsMultipleSelection: true) { result in
            if let files = try? result.get() { Task { await model.add(files, to: writing) } }
        }
        .onDisappear {
            // Only on the way out, not when a sheet or another window covers it.
            guard model.writing !== writing else { return }
            Task {
                await writing.leave()
                await model.store.refresh()
            }
        }
    }

    private var questionButtons: some View {
        HStack(spacing: 4) {
            if writing.canAskAgain {
                Button("Ask something else") { Task { await writing.askAgain() } }
            }
            if writing.passages.count > 1 {
                Button("Skip this question") { Task { await writing.dropQuestion() } }
            }
        }
        .buttonStyle(QuietStyle())
        .padding(.top, -14)
        .padding(.leading, 6)
        .disabled(writing.incoming != nil)
    }

    @ToolbarContentBuilder
    private var tools: some ToolbarContent {
        ToolbarItem { FiveMinutes(writing: writing) }
        ToolbarItem {
            Button("Add Photos", systemImage: "photo.badge.plus") { isAdding = true }
                .help("Add photos or videos")
        }
        ToolbarItem {
            Toggle("Interviewer", systemImage: "questionmark.bubble", isOn: .init(
                get: { writing.isInterviewing }, set: { writing.setInterviewing($0) }))
                .help(writing.isInterviewing ? "Stop asking me questions" : "Ask me questions as I write")
        }
        ToolbarItem {
            Menu {
                Picker("Who it’s for", selection: .init(get: { writing.audience }, set: { writing.share(with: $0) })) {
                    ForEach(Audience.allCases, id: \.self) { Label($0.label, systemImage: $0.symbol).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                Label(writing.audience.label, systemImage: writing.audience.symbol).labelStyle(.titleAndIcon)
            }
        }
        ToolbarSpacer(.fixed)
        ToolbarItem(placement: .primaryAction) {
            Button(writing.isFinishing ? "Posting…" : "Post") {
                Task { if let id = await writing.finish() { model.finished(writing, id) } }
            }
            .buttonStyle(.glassProminent)
            .tint(Style.accent)
            .keyboardShortcut(writing.isInterviewing ? nil : KeyboardShortcut(.return, modifiers: .command))
            .disabled(!writing.canFinish)
        }
    }
}

/// Five minutes is the least to write for. A ring that fills, and nothing else.
private struct FiveMinutes: View {
    let writing: Writing

    var body: some View {
        if writing.startedAt != nil {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let progress = writing.progress(at: context.date)
                ZStack {
                    Circle().stroke(Style.ink.opacity(0.12), lineWidth: 2.5)
                    Circle().trim(from: 0, to: progress)
                        .stroke(Style.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    if progress >= 1 {
                        Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Style.accent)
                    }
                }
                .frame(width: 18, height: 18)
                .padding(8)
                .onChange(of: progress >= 1, initial: true) { _, done in if done { writing.timeIsUp() } }
            }
            .help("Five minutes of writing")
            .accessibilityLabel("Five minutes of writing")
        }
    }
}

/// A photo that wasn't taken today can bring its day with it.
private struct DayOffer: View {
    let day: String
    let answer: (Bool) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text("Taken \(JournalText.day(day)).").font(Style.serif(15).italic()).foregroundStyle(Style.ink.opacity(0.75))
            Spacer(minLength: 8)
            Button("Use that day") { answer(true) }.buttonStyle(PillStyle(color: Template.photo.color))
            Button("Keep today") { answer(false) }.buttonStyle(QuietStyle())
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(Template.photo.color.opacity(0.09), in: .capsule)
    }
}

private struct WritingPhotos: View {
    let writing: Writing

    private var height: CGFloat { writing.photos.count == 1 ? 380 : 200 }

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: min(3, writing.photos.count)), spacing: 6
        ) {
            ForEach(writing.photos) { photo in
                tile(photo)
                    .frame(height: height)
                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if photo.remote == nil {
                            ProgressView().controlSize(.small).padding(10)
                        } else {
                            Button { Task { await writing.remove(photo) } } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(.black.opacity(0.5), in: .circle)
                                    .contentShape(.circle)
                            }
                            .buttonStyle(.plain)
                            .padding(8)
                            .accessibilityLabel("Remove photo")
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private func tile(_ photo: Writing.Photo) -> some View {
        if let preview = photo.preview.flatMap(NSImage.init(data:)) {
            Color.clear.overlay { Image(nsImage: preview).resizable().scaledToFill() }.clipped()
                .opacity(photo.remote == nil ? 0.6 : 1)
        } else if let remote = photo.remote {
            Picture(remote)
        }
    }
}

/// Changing a post that's already up: its title and the writer's own passages.
/// What the interviewer asked stays as it was.
struct EditPage: View {
    let id: UUID
    @Environment(AppModel.self) private var model
    @State private var title = ""
    @State private var messages: [Entry.Message]?
    @State private var isSaving = false

    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 24) {
                if messages != nil {
                    PaperField(prompt: "Title", text: $title, font: Style.serif(38, .semibold))
                    ForEach(messages ?? []) { message in
                        if message.role == .assistant {
                            QuestionWords(message.content)
                        } else {
                            WritingText(text: text(of: message.id))
                        }
                    }
                }
            }
            .frame(maxWidth: Style.pageWidth, alignment: .leading)
            .padding(.horizontal, 48)
            .padding(.top, 24)
            .padding(.bottom, 120)
        }
        .background { Style.paper.ignoresSafeArea() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Save") { Task { await save() } }
                    .buttonStyle(.glassProminent)
                    .tint(Style.accent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(messages == nil || isSaving)
            }
        }
        .task {
            guard messages == nil else { return }
            do {
                let entry = try await model.store.backend.entry(id)
                title = entry.post.title ?? ""
                messages = entry.messages
            } catch {
                model.store.problem = error.localizedDescription
            }
        }
    }

    private func text(of id: UUID) -> Binding<String> {
        Binding {
            messages?.first { $0.id == id }?.content ?? ""
        } set: { text in
            guard let at = messages?.firstIndex(where: { $0.id == id }) else { return }
            messages?[at].content = text
        }
    }

    private func save() async {
        guard let messages else { return }
        isSaving = true
        if await model.store.make(.editText(id, title: title, messages: messages.filter { $0.role == .user })),
           model.path.last == .edit(id) {
            model.path.removeLast()
        }
        isSaving = false
    }
}
