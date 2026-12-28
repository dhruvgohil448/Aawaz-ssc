import SwiftUI

@main
struct AwaazApp: App {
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
            .tint(Palette.violet)
            .buttonStyle(.plain)
            .preferredColorScheme(.light)
    }
}

struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var intro = !CommandLine.arguments.contains("--skip-welcome")

    var body: some View {
        Group {
            if intro {
                WelcomeView { intro = false }
            } else {
                ConversationView { intro = true }
            }
        }
        .foregroundStyle(Palette.ink)
        .animation(reduced ? nil : .easeInOut(duration: 0.24), value: intro)
    }
}
