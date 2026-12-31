import SwiftUI
import AVFoundation
import CoreImage
import Vision
import simd

/// Vision runs on the capture queue. Only the current preview leaves it.
/// The capture session, output delegate and frame conversion share a serial queue.
private final class FrameSource: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let queue = DispatchQueue(label: "Awaaz.video", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let context = CIContext(options: [.cacheIntermediates: false])
    // AVCapture discards late input frames, but it can't see a backlog on
    // the main queue. Keep at most one converted preview in transit.
    private let delivery = DispatchSemaphore(value: 1)
    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var lastFrame: TimeInterval = 0
    private var receive: ((CGImage, SignCapture.Observation, TimeInterval) -> Void)?

    func start(receive: @escaping (CGImage, SignCapture.Observation, TimeInterval) -> Void, failure: @escaping () -> Void) {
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
            if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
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
                    connection.isVideoMirrored = false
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
        if let coordinator {
            let angle = coordinator.videoRotationAngleForHorizonLevelCapture
            if abs(angle - connection.videoRotationAngle) > 1, connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
                resetPose = true
                return
            }
        }
        guard delivery.wait(timeout: .now()) == .success else { return }
        let raw = CIImage(cvPixelBuffer: pixels)
        let scale = min(1, 800 / max(raw.extent.width, raw.extent.height))
        let image = raw.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let picture = context.createCGImage(image, from: image.extent.integral) else {
            delivery.signal()
            return
        }
        let observation = resetPose ? .reset : detect(picture)
        resetPose = false
        DispatchQueue.main.async { [delivery] in
            defer { delivery.signal() }
            guard ProcessInfo.processInfo.systemUptime - now <= SignCapture.maxGap else { return }
            receive(picture, observation, now)
        }
    }

    private var resetPose = false
    private let body = VNDetectHumanBodyPoseRequest()
    private let hands = VNDetectHumanHandPoseRequest()

    private func detect(_ image: CGImage) -> SignCapture.Observation {
        hands.maximumHandCount = 2
        let handler = VNImageRequestHandler(cgImage: image)
        do {
            try handler.perform([body, hands])
            guard let bodies = body.results, let skeleton = bodies.first else { return .lost }
            guard bodies.count == 1 else { return .reset }
            func pixel(_ point: VNRecognizedPoint) -> SIMD2<Double> {
                SIMD2(point.location.x * Double(image.width), (1-point.location.y) * Double(image.height))
            }
            let anchors = try [VNHumanBodyPoseObservation.JointName.leftShoulder, .rightShoulder, .nose]
                .map { try skeleton.recognizedPoint($0) }
            guard anchors.allSatisfy({ $0.confidence > 0.45 }) else { return .lost }
            let points = anchors.map(pixel)
            let center = (points[0] + points[1]) / 2
            let span = abs(points[0].x - points[1].x)
            guard span > 85, center.y - points[2].y > 35 else { return .lost }
            let scale = 265 / span
            let names: [VNHumanHandPoseObservation.JointName] = [
                .wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip,
                .indexMCP, .indexPIP, .indexDIP, .indexTip,
                .middleMCP, .middlePIP, .middleDIP, .middleTip,
                .ringMCP, .ringPIP, .ringDIP, .ringTip,
                .littleMCP, .littlePIP, .littleDIP, .littleTip
            ]
            guard let observations = hands.results, let hand = observations.first else { return .lost }
            guard observations.count == 1 else { return .reset }
            let joints = try names.map { try hand.recognizedPoint($0) }
            guard joints[0].confidence > 0.4 else { return .lost }
            let wrist = pixel(joints[0])
            // The camera feed is unmirrored. Prefer the body association over
            // handedness inferred from a single, possibly occluded handshape.
            let right = try skeleton.recognizedPoint(.rightWrist)
            let left = try skeleton.recognizedPoint(.leftWrist)
            if right.confidence >= 0.35 {
                guard simd_distance(wrist, pixel(right)) < span * 0.42 else { return .reset }
            } else if hand.chirality != .right { return .lost }
            if left.confidence >= 0.5 && simd_distance(wrist, pixel(left)) < span * 0.16 { return .reset }
            let offset = wrist - center
            let y = 452 + offset.y * (offset.y < 0 ? 158 / (center.y - points[2].y) : 0.91 * scale)
            if y >= 585 { return .lowered }
            guard SignFrame.landmarks.allSatisfy({ joints[$0].confidence > 0.25 }) else { return .lost }
            let origin = SIMD2(352 + offset.x * scale, y)
            let projected = joints.map { origin + (pixel($0) - wrist) * scale }
            guard let frame = SignFrame(projected) else { return .lost }
            return .raised(frame)
        } catch { return .lost }
    }
}

@MainActor final class ReplyCamera: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var image: CGImage?
    @Published private(set) var status = ""
    private var source: FrameSource?
    private var token = UUID()
    private var capture = SignCapture()
    private var lastArrival: TimeInterval = 0
    private var unclear = false
    private var evaluating = false
    private var active = false
    private var pendingStart: (() -> Void)?

    func sceneChanged(_ phase: ScenePhase) {
        active = phase == .active
        if active {
            let start = pendingStart
            pendingStart = nil
            start?()
        } else if phase == .background || source != nil {
            clear()
        }
    }

    func open(matched: @escaping (String) -> Void) {
        clear()
        guard active else { return }
        guard !Media.isSimulator else { status = "Live signing needs a physical camera."; return }
        let run = token
        running = true
        status = "Opening camera…"
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async {
                guard let self, self.token == run else { return }
                guard granted else {
                    let restricted = AVCaptureDevice.authorizationStatus(for: .video) == .restricted
                    self.fail(restricted ? "Camera access is restricted. You can type a reply."
                              : "Allow camera access in Settings to sign, or type a reply.")
                    return
                }
                // The permission alert can temporarily make the scene inactive.
                if self.active { self.begin(run, matched) }
                else { self.pendingStart = { [weak self] in self?.begin(run, matched) } }
            }
        }
    }

    private func begin(_ run: UUID, _ matched: @escaping (String) -> Void) {
        guard token == run, active else { return }
        let source = FrameSource()
        self.source = source
        lastArrival = ProcessInfo.processInfo.systemUptime
        source.start { [weak self] frame, observation, time in
            guard let self, self.token == run else { return }
            self.lastArrival = time
            self.image = frame
            self.accept(observation, at: time, matched)
        } failure: { [weak self] in
            guard self?.token == run else { return }
            self?.fail("Camera unavailable. Check camera access and try again.")
        }
        checkFrames(run)
    }

    private func checkFrames(_ run: UUID) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.token == run else { return }
            if ProcessInfo.processInfo.systemUptime - self.lastArrival >= 7 {
                self.fail("Camera stopped responding. Try again.")
            } else { self.checkFrames(run) }
        }
    }

    private func accept(_ observation: SignCapture.Observation, at time: TimeInterval,
                        _ matched: @escaping (String) -> Void) {
        guard !evaluating else { return }
        switch capture.observe(observation, at: time) {
        case .waiting:
            if !unclear { status = "Show your shoulders and lowered right hand." }
        case .ready:
            status = unclear ? "Unclear sign. Ready to try again." : "Ready for one sign"
        case .tracking:
            unclear = false
            status = "Tracking • Lower your hand to finish"
        case .evaluate(let frames):
            let run = token
            evaluating = true
            status = "Checking the sign…"
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let word = SignMatcher.match(frames)
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.token == run else { return }
                    self.evaluating = false
                    guard let word else {
                        self.unclear = true
                        self.status = "Unclear sign. Lower your hand and try again."
                        return
                    }
                    self.clear()
                    matched(word)
                }
            }
        }
    }

    private func fail(_ reason: String) { clear(); status = reason }

    func clear() {
        token = UUID()
        pendingStart = nil
        source?.stop()
        source = nil
        image = nil
        running = false
        evaluating = false
        status = ""
        unclear = false
        capture = SignCapture()
    }

    deinit { source?.stop() }
}
