# Local TinyASR recognition — opt-in ABI10 source lab

This branch is source-only. The existing Familiar voice preview, `VoiceCaptureRepository`, auth/chat flow and runtime settings UI remain unchanged. No microphone permission, capture, network, automatic transcript sending, Core call, persistent recording, model or executable asset is added. There is no app-visible switch to the native lab. No actual mobile build.

## Provenance and boundaries

- Exact upstream revision `c2e03f26442ab2e4b9e14c3919a85eede2f86d84`, C ABI10, official headers/source from independently verified native kit. Kit SHA256 `daf01604d1d4f1551e27563cd5de99fd3647e71bf8ff3871d752346f023b2258`. Windows x64 DLL SHA256 `f9c795b180f8c8ea3d2ece636228734f2799a051c2b3e9067124a5bec5f48030` (1,572,864 B); Linux x64 SO SHA256 `9a1e04b0249b7199713ddfe20c131806efe95b1eaa843430ce43727a185a12fa` (1,591,240 B). Only these hashes/ABIs are allowed by this lab. Do not copy binaries or model files into this repository.
- `TinyAsrLabArtifacts` requires trusted locally composed expected hashes, exact sizes, canonical absolute regular file paths, and host ABI. Model/VAD data must be provided through a separately verified, read-only/application-private immutable provisioning step; a caller-supplied digest is not a trusted manifest. A hash check cannot prevent concurrent malicious replacement, so arbitrary writable paths/URL downloads are not supported. No production model provisioning is implemented here.
- `tinyasr_version()==10` and all used C symbols checked before model allocation. Use `size_t` as Dart FFI `Size`, `uint32_t` as `Uint32`, clock native function pointer NULL, one native thread, no callbacks/context/paragraph/LID configuration. No model or raw pointer crosses the worker isolate. Native C calls are synchronous; never kill/dispose a running FFI call; native panic=abort is not catchable in Dart. A future desktop production service may need separate process containment.
- Caller supplies exactly signed little-endian PCM16 mono 16 kHz, not WAV bytes; nonconforming formats are rejected; no implicit lossy resample or downmix. Convert to Float32 [-1,1); chunks ≤16,000 samples, utterance ≤120 seconds. Maximum one request in flight (busy/backpressure, no queue growth). Capture/resampling must be verified separately.
- `TinyAsrWorkerEngine` owns one model, one child generation; finish once, cancel is idempotent, child freed before model and dynamic-library handle; allocator-owned inputs freed in finally/arena. Borrowed C UTF8 copied immediately, never freed by caller; malformed/unknown JSON rejects and closes session. Model language is selected from exact reported labels, no autodetect claim. `replace`, `commit`, `partial` and `eou` are only recognition observations; repeated words are not blindly deduplicated. No event can authorize a command or send a chat message. Actual future capture must bind generation to chat/account/authorization and discard on chat switch, background lock, sign-out or explicit cancel. Late results are suppressed by generation invalidation before waiting for native return. No persistence of audio or transcript.

## Evidence and how to repeat

The existing separate Windows **Python C API** smoke on the exact DLL used a synthetic 5.76 s PCM clip; session fed chunks faster than real time (1642 ms, 14 partial / 2 EOU / 2 commit), file 222 ms, both matched expected text. Parent confirmed actual CLI 24/24 too. These are native recognition results, **not** live dialogue latency, Flutter recognition, microphone or mobile device proof.

Linux Dart opt-in test verifies exact existing `.so` SHA, all ten used symbol lookups and `tinyasr_version` on a separate isolate, then closes library; no model, session or input audio is loaded. Pure fake native tests cover full serial isolate command/reply lifecycle, PCM boundaries, cancellation/backpressure, invalid responses, duplicate EOU/commit, no action/approval type, borrowed buffer copy, generation discard, and release ordering. Full app regression remains synthetic. With FVM Flutter 3.47.5 / Dart 3.13.4:

```sh
fvm flutter pub get --offline --enforce-lockfile
fvm flutter analyze --no-pub
fvm flutter test --no-pub
# Separate verified Linux native ABI only; path is canonical absolute.
FAMILIAR_TINYASR_LINUX_LIBRARY=/approved/path/libtinyasr.so \
  fvm flutter test --no-pub test/tinyasr_native_abi_opt_in_test.dart
```

Cloud has no authorized raw recognizer/VAD. Positive Dart-native model load, streaming recognition, actual UI/capture/session interop and Windows DLL through Dart remain unverified. Do not claim them from the Python proof. No public binary/model, no new package versions; existing `ffi` locked 2.2.0 becomes direct.

## Mobile next gates (not performed)

iOS: pinned Rust targets `aarch64-apple-ios` and `aarch64-apple-ios-sim` separately, official Xcode SDK and app minimum deployment target, static `libtinyasr.a`, XCFramework, explicit symbol retention with static lookup, signed device and simulator smoke. Android: official pinned NDK arm64-v8a cdylib; release ABI/exports, ELF NEEDED, 16KiB page alignment, native packaging and physical device. Lab gate intentionally rejects both platforms until separately verified approved artifacts and packaging; no downloading executable code. Benchmark A-series/Android real-time and thermal/battery behavior. Add explicit microphone permission, opt-in and user-controlled lifecycle, verified native capture/resampling and explicit send separately, never auto-send EOU.

Licensing: TinyASR pinned upstream Apache-2.0; preserve applicable upstream LICENSE, authors, NOTICE/source references; Silero VAD MIT and model notices separately. Check final Rust toolchain/binary and model redistribution licenses before packaging. No models or redistributable native code included here. Primary upstream header: https://github.com/dkaraush/tinyasr/blob/c2e03f26442ab2e4b9e14c3919a85eede2f86d84/include/tinyasr.h .
