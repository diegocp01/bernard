import Foundation

public enum AssistantAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case proofread, rewrite, shorten, professional, casual, style, translate, ask
    case reply, explain, summarize, factCheck
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .style: "My Style"
        case .ask: "Ask AI"
        case .factCheck: "Fact-check"
        default: rawValue.capitalized
        }
    }
    public var symbol: String {
        switch self {
        case .proofread: "checkmark.circle"
        case .rewrite: "pencil.line"
        case .shorten: "text.alignleft"
        case .professional: "briefcase"
        case .casual: "sun.max"
        case .style: "signature"
        case .translate: "translate"
        case .ask: "bubble.left"
        case .reply: "arrowshape.turn.up.left"
        case .explain: "lightbulb"
        case .summarize: "text.justify.left"
        case .factCheck: "globe"
        }
    }
}

public enum ClientError: LocalizedError {
    case invalidServer, unpaired, keychain, denied, oversized, badInput, unavailable, limit, demoVoice
    public var errorDescription: String? {
        switch self {
        case .invalidServer: "Enter an HTTPS server address without a path. Simulator also accepts HTTP on localhost."
        case .unpaired: "Enter the Bernard pairing token from your Mac. Keep the OpenAI key on the server."
        case .keychain: "Couldn’t save to Keychain. Unlock your phone and check the App Group in Xcode."
        case .denied: "Check the pairing token in Bernard settings."
        case .oversized: "Choose a shorter passage or smaller image and try again."
        case .badInput: "Check the input and your model settings."
        case .unavailable: "Bernard couldn’t complete this request. Check the server and try again."
        case .limit: "Request or spending limit reached. Check Usage in Settings."
        case .demoVoice: "Pair a live server in Settings to use voice."
        }
    }
}

public struct Usage: Decodable, Sendable {
    public let requests: Int
    public let estimatedUSD: Double
    public let limitUSD: Double
    public let mock: Bool
}

public struct APIClient: Sendable {
    let settings: Settings
    private let token: String?
    public init(settings: Settings, pairingToken: String? = nil) {
        self.settings = settings
        self.token = pairingToken
    }

    private func request<T: Decodable>(_ path: String, payload: [String: Any]? = nil) async throws -> T {
        let url = try settings.endpoint().appendingPathComponent(path)
        guard let bearer = token ?? Pairing.token(for: settings.server), !bearer.isEmpty,
              !bearer.hasPrefix("sk-"), !bearer.contains(where: { $0.isWhitespace }) else { throw ClientError.unpaired }
        let local = LocalPairing(bearer)
        if bearer.contains("|"), local?.server != settings.server { throw ClientError.unpaired }
        let session = URLSession(configuration: .ephemeral, delegate: ServerTrust(local), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 65)
        req.setValue("Bearer " + (local?.token ?? bearer), forHTTPHeaderField: "Authorization")
        if let payload {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        }
        let (data, response) = try await session.data(for: req)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return try JSONDecoder().decode(T.self, from: data)
        case 401, 403: throw ClientError.denied
        case 413: throw ClientError.oversized
        case 400, 422: throw ClientError.badInput
        case 402, 429: throw ClientError.limit
        default: throw ClientError.unavailable
        }
    }
    public func usage() async throws -> Usage { try await request("usage") }

    private var preferences: [String: Any] {
        ["language": settings.language, "length": settings.length, "instructions": settings.instructions]
    }

    public func realtimeSecret() async throws -> String {
        guard !settings.demo else { throw ClientError.demoVoice }
        struct Secret: Decodable { let value: String }
        var payload = preferences
        payload["voice"] = settings.voice
        payload["model"] = settings.realtimeModel
        payload["textOnly"] = settings.textOnly
        let secret: Secret = try await request("realtime", payload: payload)
        return secret.value
    }

    public func ask(_ action: AssistantAction, text: String = "", question: String = "", image: Data? = nil, audioPCM: Data? = nil) async throws -> String {
        guard text.unicodeScalars.count <= 16000, question.unicodeScalars.count <= 8000,
              (image?.count ?? 0) <= 3 * 1024 * 1024 else { throw ClientError.oversized }
        if let audioPCM {
            guard action == .ask, !audioPCM.isEmpty, audioPCM.count % 2 == 0,
                  audioPCM.count <= 1_920_000 else { throw ClientError.badInput }
        }
        if settings.demo {
            try await Task.sleep(for: .milliseconds(350))
            return sample(action, text: text, hasImage: image != nil)
        }
        struct Result: Decodable { let answer: String }
        var payload = preferences
        payload["model"] = image == nil ? settings.textModel : settings.visionModel
        if let audioPCM {
            payload["model"] = "gpt-6.3-astra"
            payload["audio"] = audioPCM.base64EncodedString()
        }
        payload["action"] = action.rawValue
        payload["text"] = text
        payload["question"] = question
        payload["image"] = image?.base64EncodedString()
        if action == .style || action == .reply { payload["style"] = settings.style }
        let result: Result = try await request("ask", payload: payload)
        guard !result.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ClientError.unavailable }
        return result.answer
    }

    private func sample(_ action: AssistantAction, text: String, hasImage: Bool) -> String {
        if action == .reply { return "Demo · Sounds good! I’ll see you at six." }
        if hasImage { return "Demo · Image received locally. Connect your server to analyze it." }
        if action == .proofread, !text.isEmpty {
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "teh ", with: "the ").replacingOccurrences(of: "  ", with: " ")
            return clean.prefix(1).uppercased() + clean.dropFirst()
        }
        return "Demo · Your request stayed on this iPhone. Connect a server in Settings for a live answer."
    }
}
