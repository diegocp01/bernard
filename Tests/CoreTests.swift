import XCTest
import BernardCore

final class CoreTests: XCTestCase {
    func testDemoCanRunWithNoCredentialsOrEndpoint() async throws {
        var settings = Settings()
        settings.server = ""
        let result = try await APIClient(settings: settings).ask(.proofread, text: "teh  test")
        XCTAssertEqual(result, "The test")
    }

    func testRejectInsecureRemoteAndRedirectLikeEndpoints() throws {
        var config = Settings()
        for url in ["http://10.0.0.1", "http://localhost.evil.com", "https://you:password@server",
                    "https://server/path", "https://server?key=123", "file:///tmp", ""] {
            config.server = url
            XCTAssertThrowsError(try config.endpoint())
        }
        config.server = "https://home.local:8000"
        XCTAssertEqual(try config.endpoint().host, "home.local")
    }

    func testSelectionAndStaleDraft() throws {
        let draft = "👋🏾 café | teh  test | 🎉"
        let selection = try XCTUnwrap(Passage(draft, (draft as NSString).range(of: "teh  test")))
        XCTAssertEqual(selection.text, "teh  test")
        XCTAssertEqual(selection.applying("the test", to: draft), "👋🏾 café | the test | 🎉")
        XCTAssertNil(selection.applying("y", to: draft + " "))
        XCTAssertNil(selection.applying("y", to: draft.decomposedStringWithCanonicalMapping))
        XCTAssertNil(selection.applying(" ", to: draft))
        XCTAssertNil(Passage(draft, NSRange(location: 1, length: 1)))
        XCTAssertNil(Passage(draft, NSRange(location: 0, length: 0)))
    }

    func testLocalMockGatewayIfProvided() async throws {
        guard let token = ProcessInfo.processInfo.environment["BERNARD_TEST_TOKEN"] else {
            throw XCTSkip("Requires an explicitly configured loopback mock server")
        }
        var config = Settings()
        config.demo = false
        config.server = "http://127.0.0.1:18184"
        let client = APIClient(settings: config, pairingToken: token)
        let usage = try await client.usage()
        guard usage.mock else { return XCTFail("Integration checks must use the mock gateway") }
        let result = try await client.ask(.proofread, text: "test")
        XCTAssertTrue(result.hasPrefix("[Mock]"))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).jpegData(withCompressionQuality: 0.7) { _ in }
        let vision = try await client.ask(.explain, image: image)
        XCTAssertTrue(vision.contains("screen"))
        do {
            _ = try await APIClient(settings: config, pairingToken: "wrong").usage()
            XCTFail("Server must reject unauthenticated requests")
        } catch ClientError.denied { }
    }

    func testIntentChoicesMatchGateway() {
        for task in WritingTask.allCases { XCTAssertNotNil(AssistantAction(rawValue: task.rawValue)) }
        for task in ScreenAction.allCases { XCTAssertNotNil(AssistantAction(rawValue: task.rawValue)) }
    }

    func testThumbnailAndBadInput() throws {
        XCTAssertThrowsError(try Snapshot.jpeg(Data([0,1,2,3])))
        let input = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1200)).pngData { ctx in
            UIColor.blue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 900, height: 1200))
        }
        let jpeg = try Snapshot.jpeg(input)
        XCTAssertTrue(jpeg.starts(with: [0xff, 0xd8, 0xff]))
        XCTAssertLessThanOrEqual(try XCTUnwrap(UIImage(data: jpeg)).size.height, 1800)
    }
}
