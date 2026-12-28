import SwiftUI
import AVFoundation
import CoreImage

/// A five-second, silent capture. Frames never go to Photos or a temporary movie.
/// The capture session, output delegate and frame conversion share a serial queue.
private final class FrameSource: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let queue = DispatchQueue(label: "Awaaz.video", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var lastFrame: TimeInterval = 0
    private var receive: ((CGImage) -> Void)?

    func start(receive: @escaping (CGImage) -> Void, failure: @escaping () -> Void) {
        queue.async { [self] in
            #if os(iOS)
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            #else
            let device = AVCaptureDevice.default(for: .video)
            #endif
            guard let device, let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                DispatchQueue.main.async { failure() }
                return
            }
            if session.canSetSessionPreset(.medium) { session.sessionPreset = .medium }
            session.addInput(input)
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            guard session.canAddOutput(output) else {
                DispatchQueue.main.async { failure() }
                return
            }
            session.addOutput(output)
            if let connection = output.connection(with: .video) {
                let rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
                coordinator = rotation
                let angle = rotation.videoRotationAngleForHorizonLevelCapture
                if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = true
                }
            }
            self.receive = receive
            output.setSampleBufferDelegate(self, queue: queue)
            session.startRunning()
            if !session.isRunning { DispatchQueue.main.async { failure() } }
        }
    }

    func stop() {
        queue.async { [self] in
            receive = nil
            if session.isRunning { session.stopRunning() }
            for output in session.outputs {
                (output as? AVCaptureVideoDataOutput)?.setSampleBufferDelegate(nil, queue: nil)
                session.removeOutput(output)
            }
            for input in session.inputs { session.removeInput(input) }
            coordinator = nil
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard let receive, now - lastFrame >= 0.061,
              let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastFrame = now
        let raw = CIImage(cvPixelBuffer: pixels)
        let scale = min(1, 512 / max(raw.extent.width, raw.extent.height))
        let image = raw.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let picture = context.createCGImage(image, from: image.extent.integral) else { return }
        DispatchQueue.main.async { receive(picture) }
    }
}

final class ReplyCamera: ObservableObject {
    enum State: Equatable { case idle, opening, preview, recording, review, failed }
    @Published private(set) var state: State = .idle
    @Published private(set) var image: CGImage?
    @Published private(set) var remaining = 5
    @Published private(set) var problem = ""
    @Published private(set) var replaying = false
    private var source: FrameSource?
    private var clip: [(time: TimeInterval, frame: CGImage)] = []
    private var started: TimeInterval = 0
    private var token = UUID()
    private var replayTask: Task<Void, Never>?

    func open() {
        clear()
        state = .opening
        guard !Media.isSimulator else {
            fail("Use the sample or type a reply in the simulator. Camera capture is available on a device.")
            return
        }
        let run = token
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async {
                guard let self, self.token == run else { return }
                guard granted else {
                    self.fail("Camera permission is off. You can try a sample or type a reply.")
                    return
                }
                let source = FrameSource()
                self.source = source
                source.start { [weak self] frame in
                    guard let self, self.token == run else { return }
                    self.accept(frame)
                } failure: { [weak self] in
                    guard let self, self.token == run else { return }
                    self.fail("Couldn’t open a camera. Try the sample or type a reply.")
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
                    guard let self, self.token == run, self.state == .opening else { return }
                    self.fail("No video arrived. Check the camera or try the sample.")
                }
            }
        }
    }

    private func accept(_ frame: CGImage) {
        if state == .opening { state = .preview }
        guard state == .preview || state == .recording else { return }
        image = frame
        guard state == .recording else { return }
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        if elapsed >= 5 || clip.count >= 84 { finish(); return }
        remaining = max(1, 5 - Int(elapsed))
        clip.append((elapsed, frame))
    }

    func record() {
        guard state == .preview, let image else { return }
        let run = token
        started = ProcessInfo.processInfo.systemUptime
        clip = [(0, image)]
        remaining = 5
        state = .recording
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.token == run else { return }
            self.finish()
        }
    }

    func finish() {
        guard state == .recording else { return }
        token = UUID()
        source?.stop()
        source = nil
        guard clip.count > 1 else { fail("The clip was too short. Try recording again."); return }
        image = clip.first?.frame
        state = .review
    }

    func replay() {
        guard state == .review, !replaying else { return }
        replaying = true
        let run = token
        replayTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let start = ProcessInfo.processInfo.systemUptime
            for entry in self.clip {
                let delay = entry.time - (ProcessInfo.processInfo.systemUptime - start)
                if delay > 0 {
                    do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) } catch { return }
                }
                guard !Task.isCancelled, self.token == run else { return }
                self.image = entry.frame
            }
            self.replaying = false
        }
    }

    private func fail(_ reason: String) {
        clear()
        problem = reason
        state = .failed
    }

    func clear() {
        token = UUID()
        replayTask?.cancel()
        replayTask = nil
        replaying = false
        source?.stop()
        source = nil
        clip.removeAll()
        image = nil
        problem = ""
        state = .idle
    }
}
