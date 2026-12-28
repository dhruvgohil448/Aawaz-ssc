import Foundation

// Only enabled by the user for the current session. Never put credentials in
// the bundle, defaults or URLs. The endpoints are fixed and HTTPS-only.
struct OnlineLanguages {
    let key: String
    static let voices = Set(["en","hi","bn","gu","kn","ml","mr","or","pa","ta","te"])

    private func post(_ endpoint: String, body: Data, type: String = "application/json") async throws -> [String:Any] {
        guard !key.isEmpty else { throw LanguageProblem("Enter a Sarvam API key first.") }
        var request = URLRequest(url: URL(string:"https://api.sarvam.ai/" + endpoint)!)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue(type, forHTTPHeaderField:"Content-Type")
        request.setValue(key, forHTTPHeaderField:"api-subscription-key")
        let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (data,response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let object = try JSONSerialization.jsonObject(with: data) as? [String:Any] else {
            throw LanguageProblem("Online request failed. Check the key, connection and selected language.")
        }
        return object
    }

    func translate(_ text: String, code: String) async throws -> String {
        guard text.count <= 2000 else { throw LanguageProblem("Use up to 2,000 characters per online translation.") }
        let body = try JSONSerialization.data(withJSONObject: [
            "input":text, "source_language_code":Languages.serviceCode(code),
            "target_language_code":"en-IN", "model":"sarvam-translate:v1"
        ])
        let result = try await post("translate", body:body)
        guard let translation = result["translated_text"] as? String, !translation.isEmpty
        else { throw LanguageProblem("No translation was returned.") }
        return translation
    }

    func transcribe(_ url: URL, code: String) async throws -> SpokenSentence {
        let boundary = UUID().uuidString
        var body = Data()
        for (name,value) in [("model","saaras:v4"), ("mode","transcribe"),
                             ("language_code",code == "auto" ? "unknown" : Languages.serviceCode(code))] {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"speech.wav\"\r\nContent-Type: audio/wav\r\n\r\n".utf8))
        body.append(try Data(contentsOf:url))
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        let result = try await post("speech-to-text", body:body, type:"multipart/form-data; boundary=\(boundary)")
        let language = Languages.options.first { Languages.serviceCode($0.0) == result["language_code"] as? String }?.0 ?? code
        guard let words = result["transcript"] as? String, !words.isEmpty, language != "auto"
        else { throw LanguageProblem("Choose your language and try speaking again.") }
        return SpokenSentence(text: words, language: language, english: nil)
    }

    func audio(_ text: String, code: String) async throws -> Data {
        let body = try JSONSerialization.data(withJSONObject: [
            "text":text, "language_code":Languages.serviceCode(code), "model":"bulbul:v3", "pace":0.9
        ])
        let response = try await post("text-to-speech", body:body)
        guard let audio = (response["audios"] as? [String])?.first, let data = Data(base64Encoded:audio)
        else { throw LanguageProblem("No speech was returned.") }
        return data
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}
