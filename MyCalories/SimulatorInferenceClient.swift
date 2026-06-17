import Foundation

struct SimulatorInferenceClient {
    enum ClientError: LocalizedError {
        case invalidResponse
        case serverError(String)
        case noOutput

        var errorDescription: String? {
            switch self {
            case .invalidResponse:
                return "The local simulator inference server returned an invalid response."
            case .serverError(let message):
                return message
            case .noOutput:
                return "The local simulator inference server returned no text."
            }
        }
    }

    func generate(text: String, imageURL: URL?, history: [ChatMessage], maxTokens: Int) async throws -> String {
        guard let url = URL(string: "http://127.0.0.1:8765/chat/completions") else {
            throw ClientError.invalidResponse
        }

        let messages = try makeMessages(from: history, fallbackText: text, fallbackImageURL: imageURL)
        let body: [String: Any] = [
            "model": "mlx-community/LFM2.5-VL-1.6B-4bit",
            "messages": messages,
            "max_tokens": maxTokens,
            "temperature": 0.2,
            "resize_shape": [256, 256]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 240
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ClientError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Inference server failed with status \(httpResponse.statusCode)."
            throw ClientError.serverError(message)
        }

        let decoded = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
        guard let output = decoded.choices.first?.message.content, !output.isEmpty else {
            throw ClientError.noOutput
        }
        return output
    }

    private func makeMessages(from history: [ChatMessage], fallbackText: String, fallbackImageURL: URL?) throws -> [[String: Any]] {
        let mapped = try history.map { message -> [String: Any] in
            let messageImageURL = message.imageURL == fallbackImageURL ? message.imageURL : nil
            return [
                "role": message.role == .assistant ? "assistant" : "user",
                "content": try makeContent(text: message.text, imageURL: messageImageURL)
            ]
        }

        if !mapped.isEmpty {
            return mapped
        }

        return [
            [
                "role": "user",
                "content": try makeContent(text: fallbackText, imageURL: fallbackImageURL)
            ]
        ]
    }

    private func makeContent(text: String, imageURL: URL?) throws -> [[String: Any]] {
        var content: [[String: Any]] = [
            ["type": "text", "text": text]
        ]

        if let imageURL {
            let imageData = try Data(contentsOf: imageURL)
            content.append([
                "type": "image_url",
                "image_url": [
                    "url": "data:image/jpeg;base64,\(imageData.base64EncodedString())"
                ]
            ])
        }

        return content
    }
}

private struct ChatCompletionResponse: Decodable {
    let choices: [Choice]

    struct Choice: Decodable {
        let message: Message
    }

    struct Message: Decodable {
        let content: String
    }
}
