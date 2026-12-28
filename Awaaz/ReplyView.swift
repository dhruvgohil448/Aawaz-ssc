import SwiftUI
import AVFoundation

struct ReplyView: View {
    let sentence: String
    let phrase: Phrase
    private enum Step: Equatable { case start, sample, camera, edit, confirm, display }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @StateObject private var camera = ReplyCamera()
    @EnvironmentObject private var settings: LanguageSettings
    @StateObject private var audio = ReadAloud()
    @State private var step: Step = .start
    @State private var sampleFrame = 91
    @State private var scripted = false
    @State private var message = ""

    private var heading: String {
        switch step {
        case .start: return "Reply in ISL"
        case .sample: return "Sample reply"
        case .camera: return camera.state == .review ? "Review your clip" : "Sign your reply"
        case .edit: return "Type a reply"
        case .confirm: return "Check your reply"
        case .display: return "My reply"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Panel(title: heading) {
                switch step {
                case .start: start
                case .sample: sample
                case .camera: capture
                case .edit: editor
                case .confirm: confirm
                case .display: display
                }
            }
            .id(step)
        }
        .task(id: step) {
            guard step == .sample else { return }
            if reduced { sampleFrame = 107; return }
            for i in 91...137 {
                guard !Task.isCancelled, step == .sample else { return }
                sampleFrame = i
                do { try await Task.sleep(nanoseconds: 45_450_000) } catch { return }
            }
            if !Task.isCancelled && step == .sample { reviewSample() }
        }
        .onChange(of: phase, initial: false) {
            if phase == .background {
                camera.clear()
                audio.stop()
                if step == .camera { step = .start }
            }
        }
        .onDisappear {
            camera.clear()
            audio.stop()
        }
    }

    @ViewBuilder private var start: some View {
        Text("Replying to “\(sentence)”").font(.headline).foregroundStyle(Palette.subtle)
        avatar(108, caption: "Example · Camera off")
        hint("Keep your face and both hands in view. You choose the meaning of your recording.")
        Pair {
            Button { beginSample() } label: { Label("Try sample", systemImage: "play.fill") }
                .buttonStyle(ActionStyle(filled: false))
        } second: {
            Button { step = .camera; camera.open() } label: { Label("Use camera", systemImage: "camera") }
                .buttonStyle(ActionStyle())
        }
        typeButton
    }

    @ViewBuilder private var sample: some View {
        avatar(sampleFrame, caption: "Sample · Camera off")
        hint("This animation stands in for a signed reply. The suggested message is scripted.")
        Button("Review reply") { reviewSample() }.buttonStyle(ActionStyle())
    }

    private func beginSample() {
        camera.clear()
        sampleFrame = reduced ? 107 : 91
        step = .sample
    }

    private func reviewSample() {
        review(Phrase.replies[phrase.suggestedReply], asSample: true)
    }

    @ViewBuilder private var capture: some View {
        if camera.state == .failed {
            hint(camera.problem)
            Button("Try sample") { beginSample() }.buttonStyle(ActionStyle())
            if !Media.isSimulator {
                Button("Retry camera") { camera.open() }.buttonStyle(ActionStyle(filled: false))
            }
            typeButton
        } else {
            ZStack {
                Palette.ink
                if let image = camera.image {
                    Image(decorative: image, scale: 1, orientation: .up).resizable().scaledToFit()
                } else { ProgressView().tint(.white) }
            }
            .frame(height: 222).clipShape(RoundedRectangle(cornerRadius: 20))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(camera.state == .review ? "Recorded video" : "Camera preview")
            if camera.state == .review {
                Pair {
                    Button(camera.replaying ? "Playing…" : "Replay clip") { camera.replay() }
                        .buttonStyle(ActionStyle()).disabled(camera.replaying)
                } second: {
                    Button("Retake") { camera.open() }.buttonStyle(ActionStyle(filled: false))
                }
                hint("Choose or type what you signed. The clip is discarded when you leave this review.")
                quickReplies
                typeButton
            } else if camera.state == .recording {
                Button("Stop recording · \(camera.remaining) s") { camera.finish() }.buttonStyle(ActionStyle())
            } else {
                hint("Record up to five seconds without audio. Your clip stays in memory for review.")
                Button(camera.state == .preview ? "Start recording" : "Opening camera…") { camera.record() }
                    .buttonStyle(ActionStyle()).disabled(camera.state != .preview)
                typeButton
            }
        }
    }

    private var typeButton: some View {
        Button { edit() } label: { Label("Type a reply", systemImage: "keyboard") }
            .buttonStyle(ActionStyle(filled: false, height: 45))
    }

    private var quickReplies: some View {
        ChoiceGrid(choices: Phrase.replies) { value in review(value) }
    }

    @ViewBuilder private var editor: some View {
        MessageField(prompt: "Your message", text: $message, limit: 160)
        Text("Quick replies with audio").font(.headline)
        quickReplies
        hint("You can show any message in large text.")
        Button("Review reply") { review(message) }
            .buttonStyle(ActionStyle())
            .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private func edit() {
        camera.clear()
        audio.stop()
        scripted = false
        step = .edit
    }

    private func review(_ value: String, asSample: Bool = false) {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        camera.clear()
        message = text
        scripted = asSample
        step = .confirm
    }

    private var canSpeak: Bool {
        let code = Languages.detect(message)
        return ReadAloud.voice(code) != nil || (settings.online != nil && OnlineLanguages.voices.contains(code))
    }

    @ViewBuilder private var confirm: some View {
        if scripted { avatar(107, caption: "Simulated recognition") }
        HStack {
            Text(scripted ? "Sample suggestion" : "Your message").font(.subheadline.bold())
            Spacer()
            Button { edit() } label: { Label("Edit", systemImage: "square.and.pencil").frame(minHeight: 44) }
        }.foregroundStyle(Palette.violet)
        Text(message).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
        hint(canSpeak ? "Review your message. Tap Speak to play it aloud." :
                "No matching voice is available. Show this message in large text.")
        Pair {
            Button { step = .display } label: { Label("Show text", systemImage: "textformat") }
                .buttonStyle(ActionStyle(filled: !canSpeak))
        } second: {
            if canSpeak {
                Button { step = .display; audio.speak(message, code:Languages.detect(message), online:settings.online) } label: {
                    Label("Speak", systemImage: "speaker.wave.2")
                }.buttonStyle(ActionStyle())
            }
        }
        Button("Start over") { message = ""; scripted = false; step = .start }
            .buttonStyle(ActionStyle(filled: false, height: 44))
    }

    @ViewBuilder private var display: some View {
        Text(message).font(message.count > 45 ? .title.bold() : .largeTitle.bold())
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .padding(22).frame(maxWidth: .infinity, minHeight: 192)
            .background(.white, in: RoundedRectangle(cornerRadius: 23))
        if !audio.status.isEmpty {
            Text(audio.status).foregroundStyle(Palette.subtle).frame(maxWidth: .infinity)
        }
        Pair {
            if canSpeak {
                Button { audio.speak(message, code:Languages.detect(message), online:settings.online) } label: { Label("Speak", systemImage: "speaker.wave.2") }
                    .buttonStyle(ActionStyle(filled: false))
            }
        } second: {
            Button { dismiss() } label: { Label("Done", systemImage: "checkmark") }
                .buttonStyle(ActionStyle())
        }
        Button("Edit reply") { edit() }.buttonStyle(ActionStyle(filled: false, height: 44))
    }

    private func avatar(_ index: Int, caption: String) -> some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(rgb: 0xDAD2FF), Color(rgb: 0xF1EDFF)],
                           startPoint: .top, endPoint: .bottom)
            ArtworkView(name: Media.frame(index)).padding(.top, 8)
            Text(caption).font(.caption.weight(.medium)).foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Palette.ink.opacity(0.78), in: Capsule()).padding(10)
        }
        .frame(height: 218)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.body).foregroundStyle(Palette.subtle).fixedSize(horizontal: false, vertical: true)
    }
}
