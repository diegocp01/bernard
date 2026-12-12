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
