import SwiftUI
import BernardCore
import PhotosUI
import MessageUI

@main
struct BernardApp: App {
    var body: some Scene {
        WindowGroup { Home().tint(.indigo) }
    }
}

struct Home: View {
    @StateObject private var voice = VoiceSession()
    @StateObject private var screen = ScreenSession()
    @ObservedObject private var request = LaunchRequest.shared
    @State private var settings = Settings.load()
    @State private var draft = ""
    @State private var photo: PhotosPickerItem?
    @State private var image: Data?
    @State private var action = AssistantAction.ask
    @State private var result: Entry?
    @State private var selection: Passage?
    @State private var undo: (before: String, after: String)?
    @State private var pending = false
    @State private var error = ""
    @State private var sheet: Panel?
    @State private var runnerRequest: RunnerRequest?
    @State private var example: PhoneAction?
    @State private var messageBody = ""
    @Environment(\.openURL) private var openURL
    @State private var confirmShare = false
    @State private var history: [Entry] = LocalHistory.load()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    enum Panel: Int, Identifiable { case settings, history, guide, message
        var id: Int { rawValue }
    }
    var background: Color {
        scheme == .dark ? Color(red: 0.035, green: 0.042, blue: 0.08) : Color(red: 0.965, green: 0.97, blue: 0.995)
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if let request = runnerRequest {
                    Button("Starting phone action…") { runnerRequest = nil }
                        .accessibilityIdentifier("bernard.approved")
                        .accessibilityValue(request.encoded)
                        .task(id: request.id) {
                            try? await Task.sleep(for: .seconds(8))
                            if runnerRequest?.id == request.id {
                                runnerRequest = nil
                                error = "Controls timed out. Restart the Bernard Control test in Xcode."
                            }
                        }
                }
                if screen.active && !voice.active {
                    Button(role: .destructive) { screen.stop() } label: {
                        Label("Stop sharing screen", systemImage: "stop.circle.fill").font(.subheadline.bold())
                    }.buttonStyle(.bordered)
                }
                if voice.active {
                    LivePanel(voice: voice, sharing: screen.active, draft: draft, run: perform)
                } else if let example {
                    Spacer()
                    ActionReview(action: example, approve: {
                        self.example = nil
                        perform(example)
                    }, cancel: { self.example = nil }).padding(.horizontal)
                    Spacer()
                } else if result == nil && !pending {
                    hero
                } else if pending {
                    Spacer()
                    ProgressView("Thinking…")
                    Spacer()
                } else if let entry = result {
                    answer(entry)
                }
                if !error.isEmpty {
                    Text(error).font(.footnote).foregroundStyle(.red).padding(.horizontal)
                }
                if !screen.status.isEmpty && !screen.active {
                    Text(screen.status).font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
                }
                if !voice.active && !voice.status.isEmpty {
                    Text(voice.status).font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
                }
                if !voice.active && example == nil {
                    composer
                }
                controls
            }
            .multilineTextAlignment(.center)
            .padding(.bottom, 14)
            .background {
                ZStack {
                    background
                    RadialGradient(colors: [.indigo.opacity(scheme == .dark ? 0.25 : 0.12), .clear],
                                   center: UnitPoint(x: 0.5, y: 0.36), startRadius: 5, endRadius: 320)
                }.ignoresSafeArea()
            }
            .navigationTitle("Bernard").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("History", systemImage: "clock.arrow.circlepath") { sheet = .history }
                        .disabled(pending || voice.active || screen.active)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { sheet = .settings }
                        .disabled(voice.active || screen.active || pending)
                }
            }
        }
        .sheet(item: $sheet) { panel in
            switch panel {
            case .message: MessageDraft(bodyText: messageBody).ignoresSafeArea()
            case .settings: PreferencesView(settings: $settings)
            case .guide: GuideView()
            case .history: historyView
            }
        }
        .alert("Share your screen?", isPresented: $confirmShare) {
            Button("Continue") { screen.start() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("While sharing, a typed request includes the latest screen. In Live, Bernard sends a frame to OpenAI when asked about the screen or with each question if you turn that on. Hide sensitive information first.")
        }
        .onChange(of: screen.sessionID) { voice.follow = false; voice.stopWatch() }
        .onChange(of: settings.historyEnabled) {
            if !settings.historyEnabled { clearHistory() }
        }
        .onChange(of: request.voice, initial: true) {
            if request.voice {
                request.voice = false
                sheet = nil
                if !voice.active { talk() }
            }
        }
        .onChange(of: phase) {
            if phase == .background { dismissKeyboard() }
        }
        .task(id: photo) {
            guard let photo else { return }
            do {
                guard let data = try await photo.loadTransferable(type: Data.self) else { throw Snapshot.Failure.invalid }
                let jpeg = try Snapshot.jpeg(data)
                try Task.checkCancellation()
                image = jpeg
                error = ""
            } catch { if !Task.isCancelled { self.error = "Couldn’t open this image." } }
        }
    }

    var hero: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 275
            let size = min(230, max(56, geo.size.height * 0.44))
            VStack(spacing: compact ? 6 : 15) {
                Spacer(minLength: 0)
                if geo.size.height > 140 {
                    Image("Iris").resizable().scaledToFit().frame(width: size, height: size)
                        .shadow(color: .indigo.opacity(0.24), radius: 26, y: 16)
                        .accessibilityHidden(true)
                }
                Group {
                    Text(screen.active ? "What’s on screen?" : "How can I help?")
                        .font(.system(compact ? .title2 : .largeTitle, design: .rounded, weight: .semibold))
                        .minimumScaleFactor(0.7).lineLimit(1)
                    if RunnerMode.enabled && runnerRequest == nil {
                        Button("Try opening Settings", systemImage: "hand.tap") {
                            example = PhoneAction(kind: .open, value: "Settings")
                        }.font(.subheadline).accessibilityIdentifier("runner.example")
                    }
                    if settings.demo {
                        Button { sheet = .settings } label: {
                            HStack(spacing: 6) {
                                Circle().fill(.orange).frame(width: 7, height: 7)
                                Text("Demo mode").foregroundStyle(Color.secondary)
                                Text("·").foregroundStyle(Color.secondary)
                                Text("Connect server")
                                Image(systemName: "chevron.right").font(.caption2.bold())
                            }.font(.subheadline.weight(.medium))
                        }
                    } else if !screen.active {
                        Button("Set up shortcuts", systemImage: "command") { sheet = .guide }.font(.subheadline)
                    }
                }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    func answer(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image("Iris").resizable().scaledToFit().frame(width: 34, height: 34)
                Text(settings.demo ? "Demo response" : "Bernard").font(.headline)
                Spacer()
                Button("Close", systemImage: "xmark.circle.fill") { result = nil; selection = nil }
                    .labelStyle(.iconOnly).foregroundStyle(.secondary)
            }
            ScrollView {
                Text(entry.prompt).foregroundStyle(.secondary).font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 12)
                AnswerText(answer: entry.answer)
            }.multilineTextAlignment(.leading)
            HStack {
                CopyAnswer(text: entry.answer)
                if let selection, let revised = selection.applying(entry.answer, to: draft) {
                    Button("Replace", systemImage: "arrow.left.arrow.right") {
                        undo = (draft, revised)
                        draft = revised
                        self.selection = nil
                        result = nil
                    }.buttonStyle(.borderedProminent)
                }
            }.buttonStyle(.bordered)
        }.padding(.horizontal, 22).padding(.top)
    }

    var composer: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach([AssistantAction.proofread, .rewrite, .reply, .explain, .summarize, .translate, .factCheck]) { tool in
                        Button {
                            action = action == tool ? .ask : tool
                        } label: {
                            Label(tool.title, systemImage: tool.symbol)
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 14).padding(.vertical, 11)
                                .foregroundStyle(action == tool ? Color.white : .primary)
                                .background(action == tool ? Color.indigo : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                        }
                    }
                }.padding(.horizontal, 18)
            }.scrollIndicators(.hidden)
            VStack(alignment: .leading, spacing: 6) {
                if let image, let thumbnail = UIImage(data: image) {
                    Button { self.image = nil; photo = nil } label: {
                        Image(uiImage: thumbnail).resizable().scaledToFill().frame(width: 54, height: 54)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(alignment: .topTrailing) { Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .black) }
                    }.accessibilityLabel("Remove image")
                }
                if let undo, draft == undo.after {
                    Button("Undo edit", systemImage: "arrow.uturn.backward") {
                        draft = undo.before
                        self.undo = nil
                    }.font(.footnote)
                }
                HStack(alignment: .bottom, spacing: 12) {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Image(systemName: "photo").font(.title3).frame(width: 30, height: 40)
                    }.accessibilityLabel("Add image").disabled(screen.active)
                    ZStack(alignment: .leading) {
                        if draft.isEmpty {
                            Text(action == .ask ? "Ask anything…" : "Text to \(action.title.lowercased())…")
                                .foregroundStyle(.secondary).allowsHitTesting(false)
                        }
                        DraftEditor(draft: $draft) { passage, task in send(task, passage: passage) }
                            .frame(minHeight: 40)
                    }
                    Button { send(action) } label: {
                        Image(systemName: "arrow.up").font(.title3.bold()).foregroundStyle(.white)
                            .frame(width: 40, height: 40).background(.indigo, in: Circle())
                    }.accessibilityLabel("Send").disabled(pending || (draft.isEmpty && image == nil && !screen.active))
                }
            }.padding(12).padding(.leading, 3)
                .background(.background, in: RoundedRectangle(cornerRadius: 30))
                .shadow(color: .black.opacity(0.06), radius: 10, y: 3).padding(.horizontal, 18)
        }.sensoryFeedback(.selection, trigger: action)
    }

    var controls: some View {
        HStack(spacing: 12) {
            Button {
                if voice.active { voice.stop() } else { talk() }
            } label: {
                Label(voice.active ? "End Live" : "Talk", systemImage: voice.active ? "phone.down.fill" : "waveform")
                    .frame(maxWidth: .infinity, minHeight: 54).foregroundStyle(.white)
                    .background(voice.active ? Color.red : .indigo, in: Capsule())
            }
            .disabled(pending)
            if !voice.active {
                Button {
                    talk(typing: true)
                } label: {
                    Label("Live", systemImage: "bubble.left.and.text.bubble.right.fill")
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(.indigo).background(.indigo.opacity(0.12), in: Capsule())
                }.accessibilityLabel("Live text chat").disabled(pending)
            }
            Button {
                if screen.active { screen.stop() }
                else if image != nil { error = "Remove the attached image before sharing." }
                else { dismissKeyboard(); confirmShare = true }
            } label: {
                Label(screen.active ? "Stop sharing" : (voice.active ? "Share screen" : "Screen"), systemImage: screen.active ? "stop.fill" : "rectangle.on.rectangle")
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(.regularMaterial, in: Capsule()).foregroundStyle(screen.active ? Color.red : .primary)
            }
        }.font(.headline).lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, 18)
    }
    func perform(_ item: PhoneAction) {
        guard item.valid else { return }
        error = ""
        switch item.kind {
        case .draft:
            voice.stop()
            undo = (draft, item.value)
            draft = item.value
            result = nil
            action = .ask
            selection = nil
        case .message:
            guard MFMessageComposeViewController.canSendText() else {
                error = "Messages is unavailable on this device."
                return
            }
            messageBody = item.value
            sheet = .message
        case .maps, .web:
            if let url = item.searchURL {
                openURL(url) { accepted in
                    if !accepted { error = "Couldn’t open this search." }
                }
            }
        default:
            guard RunnerMode.enabled else { return }
            runnerRequest = RunnerRequest(item)
        }
    }
    func talk(typing: Bool = false) {
        dismissKeyboard()
        guard !pending else { return }
        if settings.demo { sheet = .settings; return }
        error = ""
        example = nil
        Task { await voice.start(settings: settings, screen: screen, typing: typing) }
    }
    func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    func send(_ task: AssistantAction, passage: Passage? = nil) {
        guard !pending else { return }
        dismissKeyboard()
        let source = passage?.text ?? draft
        let frame = passage == nil ? (screen.active ? screen.latestJPEG() : image) : nil
        if screen.active && passage == nil && frame == nil { error = "No screen frame available. Try again."; return }
        let isEdit = [.proofread, .rewrite, .shorten, .style, .casual, .professional, .translate].contains(task)
        selection = passage ?? (isEdit && frame == nil ? Passage(draft, NSRange(location: 0, length: draft.utf16.count)) : nil)
        error = ""
        result = nil
        pending = true
        let config = settings
        Task {
            defer { pending = false }
            do {
                let answer = try await APIClient(settings: config).ask(task, text: task == .ask ? "" : source,
                    question: task == .ask ? source : "", image: frame)
                let entry = Entry(prompt: source.isEmpty ? task.title : source, answer: answer)
                result = entry
                if frame != nil { photo = nil; image = nil }
                if selection == nil && source == draft { draft = "" }
                action = .ask
                if config.historyEnabled && settings.historyEnabled {
                    history = Array(([entry] + history).prefix(30))
                    try LocalHistory.save(history)
                }
            } catch { self.error = error.localizedDescription }
        }
    }
    func clearHistory() {
        history = []
        do { try LocalHistory.save([]) } catch { self.error = error.localizedDescription }
    }
    var historyView: some View {
        NavigationStack {
            List(history) { item in
                Button {
                    result = item
                    selection = nil
                    sheet = nil
                } label: {
                    VStack(alignment: .leading) {
                        Text(item.prompt).lineLimit(2).foregroundStyle(.primary)
                        Text(item.date, style: .relative).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .overlay {
                if history.isEmpty {
                    ContentUnavailableView("No recent answers", systemImage: "clock",
                        description: Text(settings.historyEnabled ? "Your next answer will appear here." : "Local history is off. Enable it in Settings."))
                }
            }.navigationTitle("History").toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { sheet = nil } }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear", role: .destructive) { clearHistory() }.disabled(history.isEmpty)
                }
            }
        }
    }
}
