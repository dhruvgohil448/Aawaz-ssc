import SwiftUI
import Translation

struct LanguagePicker: View {
    @EnvironmentObject private var settings: LanguageSettings
    var body: some View {
        HStack {
            Image(systemName: "globe").foregroundStyle(Palette.violet)
            Picker("Language", selection: $settings.selection) {
                ForEach(Languages.options, id: \.0) { code, label in
                    Text(label).tag(code)
                }
            }.pickerStyle(.menu).labelsHidden()
            Spacer()
            Text(settings.online == nil ? "On device" : "Sarvam online")
                .font(.caption).foregroundStyle(Palette.subtle)
        }.frame(minHeight: 38)
    }
}

struct LanguageSettingsView: View {
    @EnvironmentObject private var settings: LanguageSettings
    var body: some View {
        VStack(alignment:.leading, spacing:10) {
            Text("Language and privacy").font(.headline)
            Text("Automatic speech detection runs on this device. The offline phrasebook covers everyday requests in 13 Indian languages. Other sentences may need an Apple language download or online translation.")
                .font(.subheadline)
            DisclosureGroup("Optional online languages") {
                VStack(alignment:.leading, spacing:10) {
                    Text("Sarvam offers speech recognition and translation for the 22 scheduled Indian languages. With online processing enabled, speech recordings, text outside the phrasebook and requests for missing voices may be sent to Sarvam. Internet and your own API key are required. Charges may apply. The key stays in memory until you clear it or quit.")
                    SecureField("Sarvam API key", text:$settings.apiKey).textFieldStyle(.roundedBorder)
                    Toggle("Use Sarvam online", isOn:$settings.useOnline)
                        .disabled(settings.apiKey.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    Button("Clear key") { settings.useOnline = false; settings.apiKey = "" }
                        .foregroundStyle(Palette.violet)
                    Link("Sarvam service information", destination: URL(string:"https://docs.sarvam.ai")!)
                }.font(.subheadline).padding(.vertical,8)
            }
        }
    }
}

struct TranslationRequest: Identifiable {
    let id = UUID()
    let text: String
    let code: String
    let origin: String
    let online: OnlineLanguages?
}

struct TranslationProgress: View {
    let request: TranslationRequest
    let finish: (Result<String,Error>) -> Void
    @State private var supported = false
    private var source: Locale.Language { Locale.Language(identifier: request.code) }
    private var target: Locale.Language { Locale.Language(identifier: "en") }

    var body: some View {
        ProgressView("Translating…")
            .task {
                do {
                    if let online = request.online {
                        let english = try await online.translate(request.text, code:request.code)
                        if !Task.isCancelled { finish(.success(english)) }
                    } else if #available(macOS 15, iOS 18, *),
                              await LanguageAvailability().status(from: source, to: target) != .unsupported {
                        supported = true
                    } else {
                        throw LanguageProblem("This sentence isn’t in the offline phrasebook. Try a suggested phrase, speak it in a supported language, or enable online translation in About.")
                    }
                } catch { if !Task.isCancelled { finish(.failure(error)) } }
            }
            .background {
                if #available(macOS 15, iOS 18, *), supported {
                    Color.clear.translationTask(source:source, target:target) { session in
                        do {
                            let response = try await session.translate(request.text)
                            await MainActor.run { finish(.success(response.targetText)) }
                        } catch { await MainActor.run { finish(.failure(error)) } }
                    }
                }
            }
    }
}
