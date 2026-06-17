# Mac MLX Smoke Test

This is a small macOS command-line harness for checking that Swift MLX can load and run `mlx-community/LFM2.5-VL-1.6B-4bit` on the local Mac.

Run it from the repo root:

```sh
MacMLXSmokeTest/run.sh
```

The script builds the Swift executable, builds MLX's `mlx.metallib` for macOS, places it beside the executable, and runs a one-prompt local inference smoke test.
