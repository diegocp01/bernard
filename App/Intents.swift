import AVFoundation
import AppIntents
import BernardCore
import ImageIO
import UniformTypeIdentifiers

enum ScreenAction: String, AppEnum {
    case reply, explain, summarize, factCheck, translate, ask
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Screen action")
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .reply: "What should I reply?", .explain: "Explain this", .summarize: "Summarize this",
        .factCheck: "Fact-check using web search", .translate: "Translate this", .ask: "Ask anything"
    ]
}

struct AskScreen: AppIntent {
    static var title: LocalizedStringResource = "Ask Bernard About Screen"
    static var description = IntentDescription("Send a screenshot and optional question to Bernard. Returns text.")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @Parameter(title: "Screenshot", supportedContentTypes: [.image]) var screenshot: IntentFile
    @Parameter(title: "Action", default: .ask) var action: ScreenAction
    @Parameter(title: "Question") var question: String?

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$action) in \(\.$screenshot)") { \.$question }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        var prompt = question ?? ""
        if action == .ask && prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            prompt = try await $question.requestValue("What would you like to know?")
        }
        let image = try Snapshot.jpeg(screenshot.data)
        let answer = try await APIClient(settings: .load()).ask(AssistantAction(rawValue: action.rawValue) ?? .ask,
                                                               question: prompt, image: image)
        return .result(value: answer)
    }
}

struct AskBernard: AppIntent {
    static var title: LocalizedStringResource = "Ask Bernard"
    static var description = IntentDescription("Ask a question and receive a text answer.")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @Parameter(title: "Question", requestValueDialog: "What would you like to know?") var question: String
    static var parameterSummary: some ParameterSummary { Summary("Ask Bernard \(\.$question)") }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let answer = try await APIClient(settings: .load()).ask(.ask, question: question)
        return .result(value: answer, dialog: IntentDialog(stringLiteral: answer))
    }
}

struct BernardShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartVoice(), phrases: ["Talk to \(.applicationName)", "Start \(.applicationName)"],
                    shortTitle: "Talk to Bernard", systemImageName: "waveform")
        AppShortcut(intent: AskBernard(), phrases: ["Ask \(.applicationName)"],
                    shortTitle: "Ask Bernard", systemImageName: "bubble.left")
    }
}

enum WritingTask: String, AppEnum {
    case proofread, rewrite, shorten, professional, casual, style, translate
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Writing task")
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .proofread: "Proofread", .rewrite: "Rewrite", .shorten: "Shorten", .professional: "Professional",
        .casual: "Casual", .style: "My Style", .translate: "Translate"
    ]
}

struct EditWithBernard: AppIntent {
    static var title: LocalizedStringResource = "Edit Text with Bernard"
    static var description = IntentDescription("Edit only the text passed by your Shortcut and return a suggestion.")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @Parameter(title: "Text") var text: String
    @Parameter(title: "Task", default: .proofread) var task: WritingTask
    static var parameterSummary: some ParameterSummary { Summary("\(\.$task) \(\.$text)") }
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard let action = AssistantAction(rawValue: task.rawValue), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw ClientError.badInput }
        return .result(value: try await APIClient(settings: .load()).ask(action, text: text))
    }
}


/// A Shortcuts recording is the user's question. No speech-to-text step.
struct AskAstraAudio: AppIntent {
    static var title: LocalizedStringResource = "Ask Bernard with Audio"
    static var description = IntentDescription("Send a spoken question of up to one minute and an optional screenshot to GPT-6.3 Astra.")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @Parameter(title: "Recording", supportedContentTypes: [.audio]) var recording: IntentFile
    @Parameter(title: "Screenshot", supportedContentTypes: [.image]) var screenshot: IntentFile?
    static var parameterSummary: some ParameterSummary {
        Summary("Ask Bernard with \(\.$recording)") { \.$screenshot }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let pcm = try await SpokenQuestion.decode(recording)
        let image = try screenshot.map { try Snapshot.jpeg($0.data) }
        let answer = try await APIClient(settings: .load()).ask(.ask, image: image, audioPCM: pcm)
        return .result(value: answer)
    }
}

enum SpokenQuestion {
    enum Failure: LocalizedError {
        case invalid, tooLong
        var errorDescription: String? {
            switch self {
            case .invalid: "Use a recording with an audio track."
            case .tooLong: "Record a question of 60 seconds or less."
            }
        }
    }
    static func decode(_ file: IntentFile) async throws -> Data {
        if let url = file.fileURL, url.isFileURL { return try await pcm(from: url) }
        // Shortcuts can also pass a memory-backed file. AVAssetReader needs a URL.
        let suffix = file.type?.preferredFilenameExtension ?? "m4a"
        let temp = URL.temporaryDirectory.appending(path: UUID().uuidString).appendingPathExtension(suffix)
        defer { try? FileManager.default.removeItem(at: temp) }
        try file.data.write(to: temp, options: [.completeFileProtection, .withoutOverwriting])
        return try await pcm(from: temp)
    }
    static func pcm(from url: URL) async throws -> Data {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw Failure.invalid }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false
        ])
        guard reader.canAdd(output) else { throw Failure.invalid }
        reader.add(output)
        guard reader.startReading() else { throw Failure.invalid }
        defer { reader.cancelReading() }
        var result = Data()
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let block = CMSampleBufferGetDataBuffer(sample) else { throw Failure.invalid }
            let size = CMBlockBufferGetDataLength(block)
            guard size <= 1_920_000 - result.count else { throw Failure.tooLong }
            if size == 0 { continue }
            var chunk = Data(count: size)
            let status = chunk.withUnsafeMutableBytes { bytes in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: size, destination: bytes.baseAddress!)
            }
            guard status == noErr else { throw Failure.invalid }
            result.append(chunk)
        }
        guard reader.status == .completed, !result.isEmpty else { throw Failure.invalid }
        return result
    }
}
