import Foundation
import CoreImage
import HuggingFace
import MLX
import MLXHuggingFace
import MLXLMCommon
import MLXVLM
import os
import Tokenizers

@MainActor
final class LocalMLXService {
    private let configuration = ModelConfiguration(id: "mlx-community/LFM2.5-VL-1.6B-4bit")
    private let logger = Logger(subsystem: "com.darrellcode.MLXVLMChat", category: "LocalMLX")
    private let vlmImageDimension = 512
    private var container: ModelContainer?
    private let simulatorClient = SimulatorInferenceClient()
    let runtimeDescription: String = {
        #if targetEnvironment(simulator)
        return "Simulator: Mac local MLX server fallback"
        #elseif os(iOS)
        if ProcessInfo.processInfo.isiOSAppOnMac {
            return "iOS app on Mac: on-device MLX disabled"
        }
        return "iPhone: on-device MLX"
        #elseif os(macOS)
        return "Mac: MLX"
        #else
        return "Unsupported runtime"
        #endif
    }()

    func generate(
        text: String,
        imageURL: URL?,
        image: CIImage?,
        history: [ChatMessage],
        maxTokens: Int,
        onProgress: @escaping @Sendable (Progress) -> Void,
        onToken: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        #if targetEnvironment(simulator)
        let output = try await simulatorClient.generate(text: text, imageURL: imageURL, history: history, maxTokens: maxTokens)
        onToken(output)
        return output
        #elseif os(iOS)
        guard !ProcessInfo.processInfo.isiOSAppOnMac else {
            throw RuntimeError.iOSAppOnMacUnsupported
        }
        let modelContainer = try await load(onProgress: onProgress)
        #else
        let modelContainer = try await load(onProgress: onProgress)
        #endif

        #if !targetEnvironment(simulator)
        let currentImages: [UserInput.Image]
        if let image {
            logger.info("Using prepared CIImage for current turn: \(image.extent.width, privacy: .public)x\(image.extent.height, privacy: .public)")
            currentImages = [.ciImage(image)]
        } else if let imageURL {
            logger.info("Using image URL fallback for current turn: \(imageURL.path, privacy: .public)")
            currentImages = [.url(imageURL)]
        } else {
            currentImages = []
        }

        let chat = history.compactMap { message -> Chat.Message? in
            switch message.role {
            case .assistant:
                return Chat.Message(role: .assistant, content: message.text)
            case .user:
                let isCurrentImage = message.imageURL?.path == imageURL?.path
                let images = isCurrentImage ? currentImages : []
                return Chat.Message(role: .user, content: message.text, images: images)
            }
        }

        let inputChat = chat.isEmpty
            ? [Chat.Message(role: .user, content: text, images: currentImages)]
            : chat

        logger.info("Preparing MLX input: messages=\(inputChat.count, privacy: .public), images=\(currentImages.count, privacy: .public), resize=\(self.vlmImageDimension, privacy: .public)")
        let userInput = UserInput(
            chat: inputChat,
            processing: .init(resize: .init(width: vlmImageDimension, height: vlmImageDimension))
        )
        let sendableInput = SendableBox(userInput)

        var fullText = ""
        let stream = try await withInferenceDevice {
            try await modelContainer.perform { (context: ModelContext) in
                self.logger.info("Calling VLM processor.prepare")
                let input = try await context.processor.prepare(input: sendableInput.value)
                self.logger.info("VLM processor.prepare finished")
                let parameters = GenerateParameters(maxTokens: maxTokens, temperature: 0.2)
                self.logger.info("Starting MLX generation")
                return try MLXLMCommon.generate(input: input, parameters: parameters, context: context)
            }
        }

        for await generation in stream {
            switch generation {
            case .chunk(let token):
                fullText += token
                onToken(token)
            case .info, .toolCall:
                break
            }
        }

        logger.info("MLX generation finished: characters=\(fullText.count, privacy: .public)")
        return fullText
        #endif
    }

    private func load(onProgress: @escaping @Sendable (Progress) -> Void) async throws -> ModelContainer {
        #if !targetEnvironment(simulator)
        Memory.cacheLimit = 20 * 1024 * 1024
        #endif

        if let container {
            return container
        }

        let loaded = try await withInferenceDevice {
            try await VLMModelFactory.shared.loadContainer(
                from: #hubDownloader(),
                using: #huggingFaceTokenizerLoader(),
                configuration: configuration
            ) { progress in
                onProgress(progress)
            }
        }

        container = loaded
        return loaded
    }

    private func withInferenceDevice<R>(_ body: @Sendable () async throws -> R) async throws -> R {
        #if targetEnvironment(simulator)
        try await Device.withDefaultDevice(.cpu, body)
        #else
        try await body()
        #endif
    }
}

private enum RuntimeError: LocalizedError {
    case iOSAppOnMacUnsupported

    var errorDescription: String? {
        switch self {
        case .iOSAppOnMacUnsupported:
            return "This build is running as an iOS app on Mac. Run it on a real iPhone for on-device MLX, or use the iOS Simulator for the local development server fallback."
        }
    }
}

private struct SendableBox<Value>: @unchecked Sendable {
    let value: Value

    init(_ value: Value) {
        self.value = value
    }
}
