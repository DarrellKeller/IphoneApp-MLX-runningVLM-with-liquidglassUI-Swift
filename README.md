# IphoneApp-MLX-runningVLM-with-liquidglassUI-Swift


https://github.com/user-attachments/assets/d56836ce-32c6-4bbd-b04c-e150f55a9ceb



IphoneApp-MLX-runningVLM-with-liquidglassUI-Swift is a SwiftUI iPhone prototype for running a local vision-language model with MLX. It supports text chat, photo library uploads, camera capture, streaming responses, and an iOS 26 Liquid Glass interface.

The app is wired for local on-device inference with:

- `mlx-community/LFM2.5-VL-1.6B-4bit`
- MLX Swift / MLXLMCommon / MLXVLM
- Hugging Face model downloading and caching

## What it does

- On a real iPhone, the app uses the MLX on-device path.
- In the iOS Simulator, MLX inference is not available, so the app uses a local development server fallback at `http://127.0.0.1:8765/chat/completions`.
- The first real-device run downloads the model from Hugging Face and caches it locally.
- The shared Xcode scheme launches without attaching LLDB by default to avoid an iOS 27 debugger launch issue seen on real-device runs.

## Requirements

- Xcode 26.1.1 or newer
- iPhone with Developer Mode enabled
- Apple Development signing team configured in Xcode
- Enough free device storage for the selected model and tokenizer files

## Run on an iPhone

1. Clone the repo and open `IphoneApp-MLX-runningVLM-with-liquidglassUI-Swift.xcodeproj` in Xcode.
2. Select the `IphoneApp-MLX-runningVLM-with-liquidglassUI-Swift` scheme.
3. Connect your iPhone with Developer Mode enabled.
4. In Xcode, select your iPhone as the run destination.
5. Open the project signing settings and choose your Apple Development team.
6. If Xcode reports a bundle identifier conflict, change `PRODUCT_BUNDLE_IDENTIFIER` to a unique reverse-DNS value for your account.
7. Build and run on the phone.
8. On first launch, send a short message or attach an image. The status row will show model download/loading progress while MLX fetches and prepares the model.

The app intentionally disables Mac Designed for iPhone/iPad support. Run it on a physical iPhone for the on-device MLX path.

## Run in the iOS Simulator

The iOS Simulator does not run the on-device MLX VLM path. Simulator builds call a local OpenAI-compatible development endpoint instead:

```sh
http://127.0.0.1:8765/chat/completions
```

Use the included macOS smoke-test harness as a starting point for validating that MLX can load the default model on your Mac:

```sh
MacMLXSmokeTest/run.sh
```

If you want full simulator chat responses, run a compatible local server on port `8765` that accepts `/chat/completions` requests.

## Try other local models

The model is selected in `MyCalories/LocalMLXService.swift`:

```swift
private let configuration = ModelConfiguration(id: "mlx-community/LFM2.5-VL-1.6B-4bit")
```

To try another model:

1. Pick an MLX-compatible vision-language model from Hugging Face.
2. Replace the model id in `ModelConfiguration`.
3. Confirm the model works with `MLXVLM` and the chat/image input style used by this app.
4. Check the model size against your iPhone memory and storage budget.
5. Build and run on a physical iPhone.

Good candidates are smaller quantized MLX VLMs. Larger models may download successfully but fail during load or generation on memory-constrained devices. If a model expects different image preprocessing, update `vlmImageDimension` and the `UserInput` preparation in `LocalMLXService.swift`.

## Notes

- `MacMLXSmokeTest/` is a separate macOS command-line smoke test for local MLX setup.
