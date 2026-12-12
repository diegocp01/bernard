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
