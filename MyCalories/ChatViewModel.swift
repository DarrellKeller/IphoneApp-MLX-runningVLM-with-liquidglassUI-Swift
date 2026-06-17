import Foundation
import CoreImage
import UIKit

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = [
        ChatMessage(
            role: .assistant,
            text: "Send a message, attach a photo, or take a picture. I can answer questions about text and images."
        )
    ]
    @Published var draft = ""
    @Published var selectedImage: UIImage?
    @Published var isSending = false
    @Published var errorMessage: String?
    @Published var modelStatus: String
    @Published var modelDownloadProgress: Double?

    private let localAI = LocalMLXService()
    private var didStartSmokeConversation = false

    init() {
        modelStatus = localAI.runtimeDescription
    }

    var canSend: Bool {
        !isSending && (!draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedImage != nil)
    }

    func clearConversation() {
        messages = [
            ChatMessage(
                role: .assistant,
                text: "Conversation cleared. Send a new message or image when ready."
            )
        ]
    }

    func send() async {
        let trimmedDraft = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend else { return }

        let preparedImage = try? selectedImage?.preparedForLocalInference()
        let imageURL = try? preparedImage?.persist()
        let userMessage = ChatMessage(
            role: .user,
            text: trimmedDraft.isEmpty ? "What do you see in this image?" : trimmedDraft,
            imageURL: imageURL
        )

        messages.append(userMessage)
        draft = ""
        selectedImage = nil
        errorMessage = nil
        isSending = true

        do {
            modelStatus = "\(localAI.runtimeDescription) - loading"
            modelDownloadProgress = nil
            let response = try await localAI.generate(
                text: userMessage.text,
                imageURL: imageURL,
                image: preparedImage?.ciImage,
                history: messages,
                maxTokens: 160,
                onProgress: { [weak self] progress in
                    Task { @MainActor in
                        self?.modelDownloadProgress = progress.fractionCompleted
                        self?.modelStatus = "\(self?.localAI.runtimeDescription ?? "Local MLX") - downloading"
                    }
                },
                onToken: { [weak self] token in
                    Task { @MainActor in
                        guard let self else { return }
                        if self.messages.last?.role != .assistant {
                            self.messages.append(ChatMessage(role: .assistant, text: ""))
                        }
                        self.messages[self.messages.count - 1].text += token
                    }
                }
            )
            if messages.last?.role != .assistant {
                messages.append(ChatMessage(role: .assistant, text: response))
            } else if messages.last?.text.isEmpty == true {
                messages[messages.count - 1].text = response
            }
            modelStatus = "\(localAI.runtimeDescription) - running"
        } catch {
            errorMessage = error.localizedDescription
            messages.append(ChatMessage(role: .assistant, text: "I could not send that request: \(error.localizedDescription)"))
        }

        isSending = false
    }

    func runSmokeConversationIfNeeded() async {
        guard ProcessInfo.processInfo.arguments.contains("--runSmokeConversation"), !didStartSmokeConversation else {
            return
        }

        didStartSmokeConversation = true
        messages = [
            ChatMessage(
                role: .assistant,
                text: "Running local model smoke conversation."
            )
        ]

        await runSmokeTurn("In one sentence, introduce yourself as a local AI assistant.", image: nil)
        await runSmokeTurn("What is shown in this uploaded image? Answer briefly.", image: UIImage.bundledSmokeImage(named: "plate-of-food", extension: "jpg"))
        await runSmokeTurn("What is shown in this second uploaded image? Answer briefly.", image: UIImage.bundledSmokeImage(named: "bowl-of-food", extension: "jpeg"))
    }

    private func runSmokeTurn(_ text: String, image: UIImage?) async {
        let preparedImage = try? image?.preparedForLocalInference()
        let imageURL = try? preparedImage?.persist()
        let userMessage = ChatMessage(role: .user, text: text, imageURL: imageURL)
        messages.append(userMessage)
        errorMessage = nil
        isSending = true

        do {
            modelStatus = "\(localAI.runtimeDescription) - loading"
            modelDownloadProgress = nil
            let response = try await localAI.generate(
                text: text,
                imageURL: imageURL,
                image: preparedImage?.ciImage,
                history: messages,
                maxTokens: 80,
                onProgress: { [weak self] progress in
                    Task { @MainActor in
                        self?.modelDownloadProgress = progress.fractionCompleted
                        self?.modelStatus = "\(self?.localAI.runtimeDescription ?? "Local MLX") - downloading"
                    }
                },
                onToken: { [weak self] token in
                    Task { @MainActor in
                        guard let self else { return }
                        if self.messages.last?.role != .assistant {
                            self.messages.append(ChatMessage(role: .assistant, text: ""))
                        }
                        self.messages[self.messages.count - 1].text += token
                    }
                }
            )
            if messages.last?.role != .assistant {
                messages.append(ChatMessage(role: .assistant, text: response))
            } else if messages.last?.text.isEmpty == true {
                messages[messages.count - 1].text = response
            }
            modelStatus = "\(localAI.runtimeDescription) - running"
        } catch {
            errorMessage = error.localizedDescription
            messages.append(ChatMessage(role: .assistant, text: "Smoke turn failed: \(error.localizedDescription)"))
        }

        isSending = false
    }
}

private struct LocalInferenceImage {
    let uiImage: UIImage
    let ciImage: CIImage

    func persist() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: "MLXVLMChatLocalImages", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let url = directory.appending(path: "\(UUID().uuidString).jpg")
        guard let data = uiImage.jpegData(compressionQuality: 0.86) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url, options: .atomic)
        return url
    }
}

private extension UIImage {
    func preparedForLocalInference() throws -> LocalInferenceImage {
        let normalizedImage = normalizedForLocalInference()
        guard let cgImage = normalizedImage.cgImage else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let ciImage = CIImage(cgImage: cgImage, options: [.colorSpace: colorSpace])
        guard ciImage.extent.width > 0, ciImage.extent.height > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }

        return LocalInferenceImage(uiImage: normalizedImage, ciImage: ciImage)
    }

    private func normalizedForLocalInference(maxDimension: CGFloat = 512) -> UIImage {
        let longestSide = max(size.width, size.height)
        let scale = longestSide > 0 ? min(1, maxDimension / longestSide) : 1
        let targetSize = CGSize(
            width: max(1, floor(size.width * scale)),
            height: max(1, floor(size.height * scale))
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            UIColor.white.setFill()
            UIBezierPath(rect: CGRect(origin: .zero, size: targetSize)).fill()
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    static func bundledSmokeImage(named name: String, extension ext: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else {
            return nil
        }
        return UIImage(contentsOfFile: url.path)
    }
}
