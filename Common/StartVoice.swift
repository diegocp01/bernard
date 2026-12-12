import AppIntents
import Combine

@MainActor
final class LaunchRequest: ObservableObject {
    static let shared = LaunchRequest()
    @Published var voice = false
}

struct StartVoice: AppIntent {
    static var title: LocalizedStringResource = "Talk to Bernard"
    static var description = IntentDescription("Open Bernard and start a voice conversation.")
    static var openAppWhenRun = true
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult {
        LaunchRequest.shared.voice = true
        return .result()
    }
}
