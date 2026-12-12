import SwiftUI
import UniformTypeIdentifiers
import BernardCore

final class ActionViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        let host = UIHostingController(rootView: WritingSheet(items: items) { [weak self] answer in
            self?.finish(answer)
        })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    private func finish(_ answer: String?) {
        guard let context = extensionContext else { return }
        guard let answer, !answer.isEmpty else {
            context.cancelRequest(withError: CocoaError(.userCancelled))
            return
        }
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: answer]],
                                     options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
        // A host can consume returned text, but only the host controls its selection.
        let output = NSExtensionItem()
        output.attributedContentText = NSAttributedString(string: answer)
        output.attachments = [NSItemProvider(object: answer as NSString)]
        context.completeRequest(returningItems: [output])
    }
}

private struct SharedInput {
    var text = ""
    var jpeg: Data?

    /// Resolve exactly one source. Never combine a host's extra metadata, links or
    /// attachments with the passage or image displayed for review.
    static func read(_ items: [NSExtensionItem]) async throws -> Self {
        for item in items {
            for provider in item.attachments ?? [] {
                let textType = provider.registeredTypeIdentifiers.compactMap { UTType($0) }
                    .first { $0.conforms(to: .plainText) || $0 == .text }
                if let type = textType ?? (provider.hasItemConformingToTypeIdentifier(UTType.rtf.identifier) ? .rtf : nil) {
                    let value = await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
                        provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { item, _ in
                            if let string = item as? String {
                                continuation.resume(returning: string)
                            } else if let richText = item as? NSAttributedString {
                                continuation.resume(returning: richText.string)
                            } else if let data = item as? Data, type != .rtf {
                                let encoding: String.Encoding = type == .utf16PlainText || type == .utf16ExternalPlainText
                                    ? .utf16 : .utf8
                                continuation.resume(returning: String(data: data, encoding: encoding))
                            } else if let data = item as? Data, type == .rtf {
                                let attributed = try? NSAttributedString(
                                    data: data, options: [.documentType: NSAttributedString.DocumentType.rtf],
                                    documentAttributes: nil
                                )
                                continuation.resume(returning: attributed?.string)
                            } else {
                                continuation.resume(returning: nil)
                            }
                        }
                    }
                    if let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return Self(text: value)
                    }
                }
                if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    let jpeg: Data = try await withCheckedThrowingContinuation { continuation in
                        provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                            guard let data else { return continuation.resume(throwing: Snapshot.Failure.invalid) }
                            continuation.resume(with: Result { try Snapshot.jpeg(data) })
                        }
                    }
                    return Self(jpeg: jpeg)
                }
            }
            if let value = item.attributedContentText?.string,
               !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return Self(text: value)
            }
        }
        throw ClientError.badInput
    }
}

private struct WritingSheet: View {
    let items: [NSExtensionItem]
    let finish: (String?) -> Void
    private let settings = Settings.load()
    @State private var input: SharedInput?
    @State private var failedToRead = false
    @State private var selected: AssistantAction?
    @State private var question = ""
    @State private var answer = ""
    @State private var failure: String?
    @State private var request: Task<Void, Never>?
    @FocusState private var asking: Bool

    var body: some View {
        NavigationStack {
            Group {
                if let input {
                    editor(input)
                } else if failedToRead {
                    ContentUnavailableView("Nothing to review", systemImage: "text.magnifyingglass",
                                           description: Text("Select a passage or one image and share it again."))
                } else {
                    ProgressView("Opening selection…")
                }
            }
            .navigationTitle("Bernard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        request?.cancel()
                        finish(nil)
                    }
                }
                if settings.demo {
                    ToolbarItem(placement: .topBarTrailing) {
                        Text("Demo").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .tint(.indigo)
        .task {
            guard input == nil else { return }
            do { input = try await SharedInput.read(items) }
            catch { failedToRead = true }
        }
        .onDisappear { request?.cancel() }
    }

    private func editor(_ input: SharedInput) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let selected {
                    if let failure {
                        Label(failure, systemImage: "exclamationmark.circle")
                            .font(.callout).foregroundStyle(.secondary)
                    } else if request != nil {
                        ProgressView("Working…").frame(maxWidth: .infinity).padding()
                    } else {
                        Label(selected.title, systemImage: selected.symbol)
                            .font(.headline).foregroundStyle(.indigo)
                        Text(verbatim: answer).lineSpacing(4).textSelection(.enabled)
                    }
                    HStack {
                        Button("Other tools", systemImage: "chevron.left") {
                            self.selected = nil
                            answer = ""
                            failure = nil
                        }
                        Spacer()
                        Button("Try again", systemImage: "arrow.clockwise") { run(selected, input) }
                    }
                    .font(.subheadline.weight(.medium)).disabled(request != nil)
                    Divider()
                } else {
                    tools(input)
                    Text(settings.demo ? "Demo processes this selection on your iPhone."
                         : "Tap a tool or send a question to share the original below with your server and OpenAI.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Text("Original").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                if let data = input.jpeg, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .accessibilityLabel("Shared image")
                } else {
                    Text(verbatim: input.text)
                        .lineSpacing(4).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding()
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 18))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if !answer.isEmpty {
                VStack(spacing: 8) {
                    Button { finish(answer) } label: {
                        Label("Copy & Close", systemImage: "doc.on.doc")
                            .font(.headline).frame(maxWidth: .infinity)
                    }
                    .controlSize(.large).buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                    Text("Returns text to compatible apps. Paste if needed.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 20).padding(.vertical, 12).background(.bar)
            }
        }
        .sensoryFeedback(.success, trigger: answer.isEmpty) { _, empty in !empty }
    }

    @ViewBuilder private func tools(_ input: SharedInput) -> some View {
        let primary: [AssistantAction] = input.jpeg == nil ? [.proofread, .rewrite] : [.reply, .explain]
        let secondary: [AssistantAction] = input.jpeg == nil
            ? [.shorten, .professional, .casual, .style, .translate, .reply, .summarize]
            : [.summarize, .translate, .factCheck]
        ViewThatFits(in: .horizontal) {
            HStack { primaryButtons(primary, input) }
            VStack { primaryButtons(primary, input) }
        }
        HStack {
            TextField("Ask about this…", text: $question, axis: .vertical)
                .lineLimit(1...4).focused($asking)
            Button("Send", systemImage: "arrow.up.circle.fill") { run(.ask, input) }
                .labelStyle(.iconOnly).font(.title)
                .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 24))
        Menu {
            ForEach(secondary) { action in
                Button(action.title, systemImage: action.symbol) { run(action, input) }
            }
        } label: {
            Label("More tools", systemImage: "ellipsis.circle").font(.subheadline.weight(.medium))
        }
    }

    private func primaryButtons(_ actions: [AssistantAction], _ input: SharedInput) -> some View {
        ForEach(actions) { action in
            Button { run(action, input) } label: {
                Label(action.title, systemImage: action.symbol)
                    .font(.headline).frame(maxWidth: .infinity)
            }
            .controlSize(.large).buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        }
    }

    private func run(_ action: AssistantAction, _ input: SharedInput) {
        guard request == nil else { return }
        asking = false
        selected = action
        answer = ""
        failure = nil
        let prompt = action == .ask ? question : ""
        request = Task {
            defer { request = nil }
            do {
                let result = try await APIClient(settings: settings).ask(
                    action, text: input.text, question: prompt, image: input.jpeg
                )
                if !Task.isCancelled { answer = result }
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }
}
