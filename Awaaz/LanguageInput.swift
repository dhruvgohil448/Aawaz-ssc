import SwiftUI
import Translation

/// Keep full language names visible when a control moves below its label.
struct SelectionRow<Content: View>: View {
    let title: String
    let symbol: String
    let content: Content

    init(title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.content = content()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                label.fixedSize()
                Spacer(minLength: 0)
                content.fixedSize()
            }
            VStack(alignment: .leading, spacing: 4) {
                label
                content
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var label: some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.subtle)
            .accessibilityHidden(true)
    }
}

struct LanguagePicker: View {
    @Binding var selection: String
    var speech = false
    var localCodes = [String]()
    private var options: [(String, String)] {
        let extra = Set(localCodes + [selection]).subtracting(Languages.options.map(\.0))
        return Languages.options + extra.sorted().map { ($0, Languages.name($0)) }
    }
    var body: some View {
        let title = speech ? "Spoken language" : "Language"
        SelectionRow(title: title, symbol: "globe") {
            Picker(title, selection: $selection) {
                Text("Auto").tag("auto")
                let languages = options.filter { $0.0 != "auto" }
                ForEach(languages.filter { !speech || localCodes.contains($0.0) }, id: \.0) { code, name in
                    Text(name).tag(code)
                }
                if speech {
                    Section("Unavailable on this device") {
                        ForEach(languages.filter { !localCodes.contains($0.0) }, id: \.0) { code, name in
                            Text(name).tag(code).disabled(true)
                        }
                    }
                }
            }
            .pickerStyle(.menu).labelsHidden().accessibilityLabel(title)
            .frame(minHeight: 44)
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct LanguageSettingsView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("On this device", systemImage: "lock.fill").font(.headline)
            Text("Speech and translation use installed Apple resources and the local phrasebook. Awaaz discards microphone recordings after processing and never saves camera frames.")
                .font(.subheadline).foregroundStyle(Palette.subtle)
        }
    }
}

struct TranslationRequest: Identifiable {
    let id = UUID()
    let text: String
    let code: String
    let origin: String
}

struct TranslationProgress: View {
    let request: TranslationRequest
    let finish: (Result<String,Error>) -> Void
    private var source: Locale.Language { Locale.Language(identifier: request.code) }
    private var target: Locale.Language { Locale.Language(identifier: "en") }

    var body: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large).accessibilityHidden(true)
            Text("Translating from " + Languages.name(request.code) + " to English on this device…")
                .font(.subheadline.weight(.medium)).foregroundStyle(Palette.subtle)
            Text(request.text)
                .font(.system(.title2, design: .rounded, weight: .semibold))
                .lineLimit(4)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity).padding(.vertical, 24)
        .task {
            do {
                guard #available(iOS 26, macOS 26, *),
                      await LanguageAvailability().status(from: source, to: target) == .installed else {
                    throw LanguageProblem("No installed translation for this sentence. Try a phrasebook example or English.")
                }
                let session = TranslationSession(installedSource: source, target: target)
                let result = try await session.translate(request.text)
                if !Task.isCancelled { finish(.success(result.targetText)) }
            } catch { if !Task.isCancelled { finish(.failure(error)) } }
        }
    }
}

struct LanguageProblem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
