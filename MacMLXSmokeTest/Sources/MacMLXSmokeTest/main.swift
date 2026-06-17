import Foundation
import HuggingFace
import MLX
import MLXHuggingFace
import MLXLMCommon
import MLXVLM
import Tokenizers

@main
struct MacMLXSmokeTest {
    static func main() async throws {
        let modelID = "mlx-community/LFM2.5-VL-1.6B-4bit"
        print("Runtime: macOS MLX")
        print("Model: \(modelID)")

        Memory.cacheLimit = 20 * 1024 * 1024

        let container = try await VLMModelFactory.shared.loadContainer(
            from: #hubDownloader(),
            using: #huggingFaceTokenizerLoader(),
            configuration: ModelConfiguration(id: modelID)
        ) { progress in
            if progress.totalUnitCount > 0 {
                let percent = Int(progress.fractionCompleted * 100)
                print("Download/load progress: \(percent)%")
            }
        }

        let input = UserInput(
            chat: [
                Chat.Message(
                    role: .user,
                    content: "Reply with exactly five words confirming local MLX works."
                )
            ],
            processing: .init(resize: .init(width: 1024, height: 1024))
        )
        let sendableInput = SendableBox(value: input)

        let stream = try await container.perform { (context: ModelContext) in
            let preparedInput = try await context.processor.prepare(input: sendableInput.value)
            let parameters = GenerateParameters(maxTokens: 24, temperature: 0.2)
            return try MLXLMCommon.generate(
                input: preparedInput,
                parameters: parameters,
                context: context
            )
        }

        print("Response:", terminator: " ")
        var response = ""
        for await generation in stream {
            switch generation {
            case .chunk(let token):
                response += token
                print(token, terminator: "")
                fflush(stdout)
            case .info, .toolCall:
                break
            }
        }
        print("")

        guard !response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SmokeTestError.emptyResponse
        }

        print("Mac MLX smoke test passed.")
    }
}

enum SmokeTestError: Error {
    case emptyResponse
}

private struct SendableBox<Value>: @unchecked Sendable {
    let value: Value
}
