import SwiftUI

@main
struct AwaazApp: App {
    init() { LocalAudio.removeAbandonedFiles() }

    var body: some Scene {
        #if os(macOS)
        Window("Awaaz", id: "main") {
            content.frame(minWidth: 510, minHeight: 530)
        }
        .defaultSize(width: 1000, height: 700)
        #else
        WindowGroup { content }
        #endif
    }

    private var content: some View {
        RootView()
            .tint(Palette.teal)
            .buttonStyle(.plain)
    }
}

struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var completed = false
    @State private var requesting = false
    #if DEBUG
    @State private var reviewing = CommandLine.arguments.contains("--show-welcome")
    private var hasStarted: Bool { completed || CommandLine.arguments.contains("--skip-welcome") }
    #else
    @State private var reviewing = false
    private var hasStarted: Bool { completed }
    #endif

    var body: some View {
        ZStack {
            if hasStarted {
                ConversationView { reviewing = true }
                    .opacity(reviewing ? 0 : 1)
                    .disabled(reviewing).accessibilityHidden(reviewing)
            }
            if reviewing || !hasStarted {
                WelcomeView {
                    if completed || Media.isSimulator {
                        completed = true
                        reviewing = false
                    } else {
                        requesting = true
                        VoiceInput.requestPermissions { _ in
                            requesting = false
                            completed = true
                            reviewing = false
                        }
                    }
                }
                    .disabled(requesting)
                    .overlay { if requesting { ProgressView().padding().background(.regularMaterial, in: Circle()) } }
                    .transition(.opacity)
            }
        }

        .foregroundStyle(Palette.ink)
        .animation(reduced ? nil : .easeInOut(duration: 0.24), value: reviewing || !hasStarted)
    }
}
