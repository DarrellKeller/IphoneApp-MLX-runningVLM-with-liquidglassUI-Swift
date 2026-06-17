import SwiftUI
import UIKit

struct ChatView: View {
    @StateObject private var viewModel = ChatViewModel()
    @State private var showingPhotoPicker = false
    @State private var showingCamera = false
    @FocusState private var composerFocused: Bool

    private var cameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    ChatHeaderView(
                        status: viewModel.modelStatus,
                        progress: viewModel.modelDownloadProgress,
                        topInset: geometry.safeAreaInsets.top,
                        onClear: viewModel.clearConversation
                    )

                    ScrollViewReader { proxy in
                        ScrollView {
                            if #available(iOS 26, *) {
                                GlassEffectContainer(spacing: 16) {
                                    messageList
                                }
                            } else {
                                messageList
                            }
                        }
                        .contentShape(Rectangle())
                        .scrollDismissesKeyboard(.interactively)
                        .onTapGesture {
                            composerFocused = false
                        }
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            ComposerView(
                                draft: $viewModel.draft,
                                selectedImage: $viewModel.selectedImage,
                                isFocused: $composerFocused,
                                canSend: viewModel.canSend,
                                isSending: viewModel.isSending,
                                cameraAvailable: cameraAvailable,
                                onPickPhoto: { showingPhotoPicker = true },
                                onOpenCamera: { showingCamera = true },
                                onSend: {
                                    composerFocused = false
                                    Task {
                                        await viewModel.send()
                                    }
                                }
                            )
                        }
                        .onChange(of: viewModel.messages) { _, messages in
                            guard let id = messages.last?.id else { return }
                            withAnimation(.easeOut(duration: 0.25)) {
                                proxy.scrollTo(id, anchor: .bottom)
                            }
                        }
                    }
                }
                .ignoresSafeArea(.container, edges: .top)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showingPhotoPicker) {
            PhotoLibraryPicker(image: $viewModel.selectedImage)
        }
        .sheet(isPresented: $showingCamera) {
            CameraPicker(image: $viewModel.selectedImage)
        }
        .alert("Request failed", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .task {
            await viewModel.runSmokeConversationIfNeeded()
        }
    }

    private var messageList: some View {
        LazyVStack(spacing: 14) {
            ForEach(viewModel.messages) { message in
                MessageBubble(message: message)
                    .id(message.id)
            }

            if viewModel.isSending {
                HStack {
                    ProgressView()
                    Text("Thinking")
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal)
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 16)
    }
}

private struct ChatHeaderView: View {
    let status: String
    let progress: Double?
    let topInset: CGFloat
    let onClear: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                Text("AI Chat")
                    .font(.system(size: 28, weight: .bold, design: .default))
                    .lineLimit(1)

                Spacer()

                Button(action: onClear) {
                    Image(systemName: "trash")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 36, height: 36)
                }
                .compactGlassButton()
                .accessibilityLabel("Clear conversation")
            }

            HStack(spacing: 8) {
                Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                    .foregroundStyle(.secondary)

                Text(status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer()

                if let progress, progress > 0, progress < 1 {
                    ProgressView(value: progress)
                        .frame(width: 74)
                        .accessibilityLabel("Model download progress")
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, max(topInset + 8, 34))
        .padding(.bottom, 10)
        .headerSurface()
    }
}

private struct MessageBubble: View {
    let message: ChatMessage

    private var isUser: Bool {
        message.role == .user
    }

    var body: some View {
        HStack(alignment: .bottom) {
            if isUser {
                Spacer(minLength: 44)
            }

            VStack(alignment: .leading, spacing: 8) {
                if let image = message.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: 220, maxHeight: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityLabel("Attached image")
                }

                Text(message.text)
                    .font(.body)
                    .foregroundStyle(isUser ? .white : .primary)
                    .textSelection(.enabled)
            }
            .padding(12)
            .messageSurface(isUser: isUser)

            if !isUser {
                Spacer(minLength: 44)
            }
        }
        .padding(.horizontal)
    }
}

private struct ComposerView: View {
    @Binding var draft: String
    @Binding var selectedImage: UIImage?
    var isFocused: FocusState<Bool>.Binding
    let canSend: Bool
    let isSending: Bool
    let cameraAvailable: Bool
    let onPickPhoto: () -> Void
    let onOpenCamera: () -> Void
    let onSend: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            attachmentPreview
            composerControls
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 22)
        .composerSurface()
    }

    @ViewBuilder
    private var attachmentPreview: some View {
        if let selectedImage {
            HStack(spacing: 12) {
                Image(uiImage: selectedImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel("Selected image preview")

                VStack(alignment: .leading, spacing: 2) {
                    Text("Image attached")
                        .font(.subheadline.weight(.semibold))
                    Text("Send it with a question or by itself.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    self.selectedImage = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove image")
            }
            .padding(10)
            .attachmentSurface()
        }
    }

    private var composerControls: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Button(action: onPickPhoto) {
                Image(systemName: "photo")
                    .frame(width: 28, height: 28)
            }
            .mediaButtonStyle()
            .accessibilityLabel("Upload image")

            Button(action: onOpenCamera) {
                Image(systemName: "camera")
                    .frame(width: 28, height: 28)
            }
            .mediaButtonStyle()
            .disabled(!cameraAvailable)
            .accessibilityLabel("Use camera")

            TextField("Message", text: $draft)
                .focused(isFocused)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.send)
                .onSubmit {
                    guard canSend, !isSending else { return }
                    onSend()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .inputSurface()
                .accessibilityIdentifier("messageComposer")

            Button(action: onSend) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 32, height: 32)
            }
            .sendButtonStyle(enabled: canSend && !isSending)
            .disabled(!canSend || isSending)
            .keyboardShortcut(.return, modifiers: [])
            .accessibilityLabel("Send message")
        }
    }
}

private extension View {
    @ViewBuilder
    func messageSurface(isUser: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        if #available(iOS 26, *) {
            self
                .foregroundStyle(isUser ? .white : .primary)
                .glassEffect(.regular.tint(isUser ? Color.accentColor.opacity(0.72) : Color.white.opacity(0.08)), in: .rect(cornerRadius: 18))
        } else {
            self
                .background(isUser ? Color.accentColor : Color(.secondarySystemGroupedBackground), in: shape)
        }
    }

    @ViewBuilder
    func composerSurface() -> some View {
        if #available(iOS 26, *) {
            self
                .background(.clear)
                .glassEffect(.regular.tint(Color.white.opacity(0.05)), in: .rect(cornerRadius: 0))
        } else {
            self.background(.bar)
        }
    }

    @ViewBuilder
    func attachmentSurface() -> some View {
        if #available(iOS 26, *) {
            self.glassEffect(.regular.tint(Color.white.opacity(0.08)), in: .rect(cornerRadius: 18))
        } else {
            self.background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    @ViewBuilder
    func inputSurface() -> some View {
        if #available(iOS 26, *) {
            self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        } else {
            self.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    @ViewBuilder
    func mediaButtonStyle() -> some View {
        if #available(iOS 26, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    func sendButtonStyle(enabled: Bool) -> some View {
        if #available(iOS 26, *) {
            self
                .foregroundStyle(enabled ? Color.white : Color.secondary)
                .glassEffect(.regular.tint(enabled ? Color.accentColor.opacity(0.85) : Color.gray.opacity(0.12)).interactive(), in: .circle)
        } else {
            self
                .foregroundStyle(enabled ? Color.white : Color.secondary)
                .background(enabled ? Color.accentColor : Color(.tertiarySystemFill), in: Circle())
        }
    }

    @ViewBuilder
    func compactGlassButton() -> some View {
        if #available(iOS 26, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    func headerSurface() -> some View {
        if #available(iOS 26, *) {
            self.glassEffect(.regular.tint(Color.white.opacity(0.05)), in: .rect(cornerRadius: 0))
        } else {
            self.background(.bar)
        }
    }
}

#Preview {
    ChatView()
}
