import Combine
import CoreImage
import CoreMedia
import Foundation
#if canImport(ScreenCaptureKit) && !targetEnvironment(simulator)
import ScreenCaptureKit
#endif

@MainActor
final class ScreenSession: ObservableObject {
    @Published private(set) var active = false
    @Published private(set) var status = ""
    private(set) var sessionID: UUID?

    // The concrete driver uses APIs introduced in iOS 27.
    private var driver: DisplayCapture?

    func start() {
        guard driver == nil else { return }
        #if canImport(ScreenCaptureKit) && !targetEnvironment(simulator)
        guard #available(iOS 27.0, *), SCContentSharingPicker.shared.isAvailable else {
            status = "Live sharing needs a supported iPhone with iOS 27. Use the screenshot shortcut instead."
            return
        }
        let capture = DisplayStream(owner: self)
        driver = capture
        status = "Confirm sharing in the system picker."
        capture.present()
        #else
        status = "Live sharing requires a physical iPhone with iOS 27. Use the screenshot shortcut instead."
        #endif
    }

    func stop() {
        driver?.stop()
        driver = nil
        sessionID = nil
        active = false
        status = ""
    }

    fileprivate func began(_ sender: DisplayCapture) {
        guard sender === driver else { return }
        sessionID = UUID()
        active = true
        status = "Sharing screen"
    }

    fileprivate func ended(_ sender: DisplayCapture, message: String) {
        guard sender === driver else { return }
        stop()
        status = message
    }

    func latestJPEG(maxBytes: Int = 1_500_000) -> Data? {
        guard active else { return nil }
        return driver?.snapshot(maxBytes: maxBytes)
    }
}

@MainActor
private protocol DisplayCapture: AnyObject {
    func stop()
    func snapshot(maxBytes: Int) -> Data?
}

#if canImport(ScreenCaptureKit) && !targetEnvironment(simulator)
@available(iOS 27.0, *)
@MainActor
private final class DisplayStream: NSObject, DisplayCapture, SCContentSharingPickerObserver, SCStreamDelegate {
    private weak var owner: ScreenSession?
    private let picker = SCContentSharingPicker.shared
    private let frames = FrameSampler()
    private var stream: SCStream?

    init(owner: ScreenSession) {
        self.owner = owner
    }

    func present() {
        picker.add(self)
        picker.isActive = true
        picker.present()
    }

    func stop() {
        owner = nil
        picker.remove(self)
        picker.isActive = false
        if let stream {
            try? stream.removeStreamOutput(frames, type: .screen)
            stream.stopCapture(completionHandler: nil)
        }
        stream = nil
        frames.clear()
    }

    func snapshot(maxBytes: Int) -> Data? {
        guard stream?.isCapturing == true else { return nil }
        return frames.jpeg(maxBytes: maxBytes)
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in owner?.ended(self, message: "") }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor in owner?.ended(self, message: "Couldn’t open the screen sharing picker.") }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker,
                                          didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        Task { @MainActor in await begin(filter) }
    }

    private func begin(_ filter: SCContentFilter) async {
        guard owner != nil, stream == nil else { return }
        let config = SCStreamConfiguration()
        config.capturesAudio = false
        let size = filter.contentRect.size
        if size.width > 0, size.height > 0 {
            let scale = min(CGFloat(filter.pointPixelScale), 1600 / max(size.width, size.height))
            if scale > 0 {
                config.width = Int(size.width * scale)
                config.height = Int(size.height * scale)
            }
        }
        let capture = SCStream(filter: filter, configuration: config, delegate: self)
        stream = capture
        do {
            try capture.addStreamOutput(frames, type: .screen, sampleHandlerQueue: frames.queue)
            try await capture.startCapture()
            guard stream === capture, let owner else {
                try? await capture.stopCapture()
                return
            }
            owner.began(self)
        } catch {
            owner?.ended(self, message: "Couldn’t start sharing. Try the screenshot shortcut.")
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in owner?.ended(self, message: "Screen sharing ended.") }
    }
}

/// Retain just the newest screen buffer. No rendering, network calls or file I/O in the video callback.
@available(iOS 27.0, *)
private final class FrameSampler: NSObject, SCStreamOutput {
    let queue = DispatchQueue(label: "Bernard.screen", qos: .userInitiated)
    // iOS can reject new Metal commands while another app is in the foreground.
    private let context = CIContext(options: [.cacheIntermediates: false, .useSoftwareRenderer: true])
    private var pixelBuffer: CVPixelBuffer?
    private var lastUpdate: TimeInterval = 0

    func clear() {
        queue.sync { pixelBuffer = nil }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen else { return }
        guard sample.isValid else { pixelBuffer = nil; return }
        lastUpdate = ProcessInfo.processInfo.systemUptime
        if let info = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
            as? [[SCStreamFrameInfo: Any]], let raw = info.first?[.status] as? Int {
            switch SCFrameStatus(rawValue: raw) {
            case .idle: return // Display unchanged.
            case .complete, .started: break
            default: pixelBuffer = nil; return // Blank, suspended or stopped.
            }
        }
        pixelBuffer = sample.imageBuffer
    }

    func jpeg(maxBytes: Int) -> Data? {
        let buffer: CVPixelBuffer? = queue.sync {
            guard ProcessInfo.processInfo.systemUptime - lastUpdate < 2 else { return nil }
            return pixelBuffer
        }
        guard let buffer, let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        let longest = max(image.extent.width, image.extent.height)
        let qualityKey = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        // Realtime runs over SCTP, where the remote SDP can restrict the size of one event.
        var scale = min(1, 1600 / longest)
        for attempt in 0..<5 {
            let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let quality = attempt == 0 ? 0.76 : 0.60
            guard let data = context.jpegRepresentation(of: scaled, colorSpace: colorSpace,
                                                         options: [qualityKey: quality]) else { return nil }
            if data.count <= maxBytes { return data }
            scale *= min(0.86, sqrt(CGFloat(maxBytes) / CGFloat(data.count)))
        }
        return nil
    }
}
#endif
