# Arcveil performance

Renderer measurements below were collected for 0.10.0, using the new shared HRTF core.

[Back to Arcveil](../README.md) · [Benchmark source](../Tests/Benchmark.swift) · [Linux verification](../linux/README.md#verification)

## Processing one second of stereo

Median elapsed milliseconds for one source on a MacBook Pro with an Apple M4 Pro, using the optimized arm64 Swift renderer. Each row represents one second of input at that rate.

| Sample rate | Direct | Native | Studio | Room |
| --- | ---: | ---: | ---: | ---: |
| 44.1 kHz | 0.11 | 0.11 | 3.29 | 3.31 |
| 48 kHz | 0.12 | 0.12 | 3.58 | 3.46 |
| 96 kHz | 0.24 | 0.23 | 11.12 | 11.17 |
| 192 kHz | 0.48 | 0.47 | 39.39 | 41.35 |

Two synthetic tones per channel, unity gain, default fitted tuning. Each mode gets one warm-up pass followed by seven timed passes of 128-frame blocks. Initialization and output checks are outside the timed interval. Direct and Native skip steady-state spatial processing. Studio and Room use the shared C HRTF renderer with sample-rate adapted filters. Prefer 44.1 or 48 kHz for lower processing cost.

The timer measures offline processing only. A 3.58 ms result **does not mean 3.58 ms of listening delay**. This test excludes audio capture, output queues, device transport, interface rendering and initialization. It cannot predict peak callback time, battery drain, system CPU load or Linux performance.

## Reproduce on Apple Silicon

From the repository root with Xcode 26 or newer, run on an otherwise idle machine.

```sh
bash build.sh
swiftc -O Sources/Space.swift Sources/Reflection.swift Sources/EarData.swift Sources/Headphone.swift Tests/Benchmark.swift -o build/bench
build/bench
```

## Verification

[Shared core tests](../Core/README.md) compare a multichannel sequence against the upstream calculation, exercise live configuration and check instance isolation.

The macOS signal checks cover four sample rates, mode changes, independent streams, mute, room decay and peak bounds. The layout check exercises short and tall panels with up to 22 sources. The updater check exercises version selection, digest rejection, bundle validation and replacement.

```sh
swiftc -O Sources/Space.swift Sources/Reflection.swift Sources/EarData.swift Sources/Headphone.swift Tests/Signal.swift -o build/check
build/check
for test in Fit WindowCheck Release; do
  swiftc -target arm64-apple-macos15.0 $(ls Sources/*.swift | grep -v /main.swift) Tests/$test.swift -o build/$test
  build/$test 0.12.0
done
python3 scripts/check-platforms.py
```

On Debian 12 x86-64 under emulation, two synthetic streams ran through isolated PipeWire and PulseAudio sessions. Muting the first reduced its peak to zero while the second stayed at 0.1665. Changing the second raised its peak to 0.1910 while the first stayed silent. Routing cleanup, X11 interface checks and portable update tests passed.

The Linux tests use a virtual output. Physical devices, native Wayland and Bazzite still need verification. For a useful performance report include the app version, platform, audio server, sample rate, connected source count, modes, output device and animation settings.

## Discrete input in 0.11.0

The eight-channel 48 kHz benchmark measured **10.90 ms** for Studio and **10.85 ms** for Room per second of input on the Apple M4 Pro. This is optimized offline processing, with one warm-up and five timed passes of 128-frame blocks. Initialization, capture, output, scheduling and interface drawing are excluded. It is not a measurement of listening latency or whole-app CPU usage.

Reproduce with `Tests/MultichannelBenchmark.swift` and the same DSP source list above. Live native routing preserved eight isolated input channels through a BlackHole 16-channel process tap. An IINA fixture also delivered all eight channels. On isolated Linux sound servers, eight-channel output checks passed with PipeWire and PulseAudio. A rear-only eight-channel source remained audible while an independent stereo source was muted. Physical IEM listening and actual game output remain separate checks.

## Routing regressions in 0.12.0

The route-retention check covers missing input and a disappearing source without losing pins. The output-isolation check uses two actual Core Audio destinations, one an isolated virtual test output. Switching one leaves the other renderer intact; simulated device disappearance and return retain both selections and reconnect them. Buffer-layout tests cover interleaved processing, separate mono left/right buffers, mono folding and transient empty callbacks. A live 48 kHz surround input to a 44.1 kHz output retained all eight isolated channels through aggregate clock conversion. This does not substitute for testing a particular USB/Bluetooth headset while physically connected.
