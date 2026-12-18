import BernardCore
import XCTest

final class VoiceTests: XCTestCase {
    func testNegotiatedMessageLimit() {
        XCTAssertEqual(VoiceSession.messageLimit(sdp: "v=0\r\na=max-message-size:4096\r\n"), 4_096)
        XCTAssertEqual(VoiceSession.messageLimit(sdp: "a=max-message-size:0"), 262_144)
        XCTAssertEqual(VoiceSession.messageLimit(sdp: "a=max-message-size:512000"), 262_144)
        for line in ["v=0", "a=max-message-size:-1", "a=max-message-size:bad"] {
            XCTAssertEqual(VoiceSession.messageLimit(sdp: line), 65_536)
        }
    }

    func testNoCaptureWithoutCurrentTurnAndSameActiveShare() throws {
        var turn = VisualTurn()
        let id = UUID()
        func unexpected() -> Data? {
            XCTFail("The screen was accessed without a valid request.")
            return nil
        }
        XCTAssertEqual(turn.take(token: nil, sharing: nil, snapshot: unexpected), .unavailable)
        turn.begin(sharing: id)
        let old = try XCTUnwrap(turn.token(for: id))
        XCTAssertEqual(turn.take(token: old, sharing: nil, snapshot: unexpected), .unavailable)
        XCTAssertEqual(turn.take(token: old, sharing: UUID(), snapshot: unexpected), .unavailable)
        turn.begin(sharing: id)
        XCTAssertEqual(turn.take(token: old, sharing: id, snapshot: unexpected), .unavailable)
        let current = try XCTUnwrap(turn.token(for: id))
        XCTAssertEqual(turn.take(token: current, sharing: id) { nil }, .unavailable)
        XCTAssertEqual(turn.take(token: current, sharing: id, snapshot: unexpected), .unavailable)
    }

    func testIdenticalJPEGIsReusedOnlyWithinOneShare() {
        var turn = VisualTurn()
        var id = UUID()
        let first = Data([1, 2, 3]), changed = Data([1, 2, 4])
        func frame(_ bytes: Data) -> VisualTurn.Frame {
            turn.begin(sharing: id)
            let token = turn.token(for: id)
            return turn.take(token: token, sharing: id) { bytes }
        }
        XCTAssertEqual(frame(first), .image(first))
        XCTAssertEqual(frame(first), .unchanged)
        XCTAssertEqual(frame(changed), .image(changed))
        id = UUID()
        XCTAssertEqual(frame(changed), .image(changed))
    }

    @MainActor
    func testDemoDoesNotActivateMicrophoneOrScreen() async {
        var settings = Settings()
        settings.demo = true
        let screen = ScreenSession()
        let voice = VoiceSession()
        await voice.start(settings: settings, screen: screen)
        XCTAssertFalse(voice.active)
        XCTAssertFalse(voice.status.isEmpty)
        XCTAssertFalse(screen.active)
        XCTAssertNil(screen.latestJPEG())
        voice.stop()
        screen.stop()
        XCTAssertNil(screen.sessionID)
    }
}

extension VoiceTests {
    func testToolsRespectSharingAndRunner() throws {
        for sharing in [true, false] {
            for runner in [true, false] {
                let body = LiveMessage.response(turn: "test", screen: sharing, runner: runner, silent: true)
                XCTAssertTrue(JSONSerialization.isValidJSONObject(body))
                XCTAssertEqual(body["output_modalities"] as? [String], ["text"])
                XCTAssertEqual((body["metadata"] as? [String: String])?["turn"], "test")
                let tools = try XCTUnwrap(body["tools"] as? [[String: Any]])
                XCTAssertEqual(tools.compactMap { $0["name"] as? String }.contains("view_screen"), sharing)
                let schema = try XCTUnwrap(tools.first?["parameters"] as? [String: Any])
                let fields = try XCTUnwrap(schema["properties"] as? [String: Any])
                let kind = try XCTUnwrap(fields["kind"] as? [String: Any])
                let names = try XCTUnwrap(kind["enum"] as? [String])
                XCTAssertEqual(names.contains("calculate"), runner)
                XCTAssertTrue(names.contains("draft"))
            }
        }
        let audio = LiveMessage.response(turn: "2", screen: false, runner: false, silent: false)
        XCTAssertEqual(audio["output_modalities"] as? [String], ["audio"])
    }

    func testUntrustedCommandsAreConstrained() {
        for command in [#"{"kind":"open","value":"com.anything.app"}"#,
                        #"{"kind":"send","value":"hello"}"#,
                        #"{"kind":"tap","value":"confirm"}"#,
                        #"{"kind":"scroll","value":"Settings sideways"}"#,
                        #"{"kind":"calculate","value":"2+3\n4"}"#,
                        #"{"kind":"settings","value":"foo\nbar"}"#] {
            XCTAssertNil(PhoneAction.parse(command, runner: true))
        }
        let command = #"{"kind":"calculate","value":"25*12"}"#
        XCTAssertNil(PhoneAction.parse(command, runner: false))
        XCTAssertEqual(PhoneAction.parse(command, runner: true)?.destination, .calculator)
        XCTAssertEqual(PhoneAction(kind: .scroll, value: "Safari up").destination, .safari)
        XCTAssertEqual(PhoneAction(kind: .scroll, value: "Maps down").destination, .maps)
        XCTAssertNil(LiveMessage.cleaned(" \n "))
        XCTAssertNil(LiveMessage.cleaned(String(repeating: "🙂", count: 2001)))
        XCTAssertEqual(LiveMessage.cleaned(" hello "), "hello")
    }

    func testReviewExpiresAndExcludesNormalActions() {
        let command = RunnerRequest(PhoneAction(kind: .open, value: "Settings"))
        XCTAssertEqual(RunnerRequest.read(command.encoded)?.id, command.id)
        XCTAssertNil(RunnerRequest.read(command.encoded, now: command.created.addingTimeInterval(9)))
        XCTAssertNil(RunnerRequest.read(command.encoded, now: command.created.addingTimeInterval(-1)))
        XCTAssertNil(RunnerRequest.read(RunnerRequest(PhoneAction(kind: .message, value: "hi")).encoded))
        XCTAssertNil(RunnerRequest.read("not base64"))
    }

    func testSearchCannotChangeDestination() throws {
        let value = "x &q=secret#frag + https://example.org"
        for kind in [PhoneAction.Kind.maps, .web] {
            let url = try XCTUnwrap(PhoneAction(kind: kind, value: value).searchURL)
            XCTAssertEqual(url.host, kind == .maps ? "maps.apple.com" : "www.google.com")
            XCTAssertEqual(url.scheme, "https")
            XCTAssertNil(url.fragment)
            XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                           [URLQueryItem(name: "q", value: value)])
        }
    }

    @MainActor
    func testIdleSessionRejectsInput() async {
        let voice = VoiceSession()
        XCTAssertTrue(voice.muted)
        XCTAssertFalse(voice.sendText("Hello"))
        await voice.toggleMic()
        XCTAssertTrue(voice.muted)
        XCTAssertTrue(voice.messages.isEmpty)
        XCTAssertNil(voice.proposal)
    }
}

extension VoiceTests {
    /// Explicit opt-in only. One billed session, synthetic text, no microphone, screen or action execution.
    @MainActor
    func testLiveConversationIfRequested() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["BERNARD_LIVE_CHECK"] == "1", let code = env["BERNARD_TEST_PAIRING"] else {
            throw XCTSkip("No live session requested")
        }
        var config = Settings()
        config.server = try XCTUnwrap(LocalPairing(code)).server
        config.demo = false
        let voice = VoiceSession()
        defer { voice.stop() }
        let screen = ScreenSession()
        await voice.start(settings: config, screen: screen, typing: true,
                          client: APIClient(settings: config, pairingToken: code))
        for _ in 0..<160 where voice.active && !voice.ready { try await Task.sleep(for: .milliseconds(200)) }
        guard voice.ready else { return XCTFail(voice.status) }
        XCTAssertTrue(voice.muted)
        for text in ["My sample town is Lisbon. Answer with only its name.",
                     "Use propose_action to find that same town in Maps."] {
            guard voice.sendText(text) else { return XCTFail(voice.status) }
            for _ in 0..<120 where voice.busy { try await Task.sleep(for: .milliseconds(200)) }
            guard voice.ready, !voice.busy else { return XCTFail(voice.status) }
        }
        XCTAssertEqual(voice.proposal?.kind, .maps)
        XCTAssertTrue(voice.proposal?.value.lowercased().contains("lisbon") == true)
        XCTAssertTrue(voice.muted)
        XCTAssertFalse(screen.active)
        voice.stop()
        XCTAssertTrue(voice.messages.isEmpty)
        XCTAssertNil(voice.proposal)
    }
}

extension VoiceTests {
    func testWatchIsBoundToOneShareAndStopsOnReturn() {
        let share = UUID()
        var watch = ScreenWatch(share: share, start: 100)
        XCTAssertEqual(watch.tick(now: 101, share: share, background: false), .wait)
        XCTAssertEqual(watch.tick(now: 102, share: share, background: true), .sample)
        XCTAssertEqual(watch.tick(now: 103, share: share, background: true), .wait)
        XCTAssertEqual(watch.tick(now: 105, share: share, background: true), .sample)
        XCTAssertEqual(watch.tick(now: 106, share: share, background: false), .stop)
        XCTAssertEqual(watch.tick(now: 109, share: nil, background: true), .stop)
        XCTAssertEqual(watch.tick(now: 110, share: UUID(), background: true), .stop)
        XCTAssertTrue(watch.changed(Data([1])))
        XCTAssertFalse(watch.changed(Data([1])))
        XCTAssertTrue(watch.changed(Data([2])))
    }

    func testWatchFrameBudgetAndDeadline() {
        let share = UUID()
        var watch = ScreenWatch(share: share, start: 0)
        let frames = (0..<300).filter {
            watch.tick(now: Double($0) / 10, share: share, background: true) == .sample
        }
        XCTAssertEqual(frames.count, 10)
        XCTAssertEqual(watch.tick(now: 30, share: share, background: true), .stop)
    }
}
