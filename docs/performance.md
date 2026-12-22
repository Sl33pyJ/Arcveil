# Arcveil performance

Renderer measurements below were collected for 0.8.0. Version 0.9.0 retains that DSP and adds microphone controls, visibility settings and a media widget. These numbers exclude those interface and control features.

[Back to Arcveil](../README.md) · [Benchmark source](../Tests/Benchmark.swift) · [Linux verification](../linux/README.md#verification)

## Processing one second of stereo

Median elapsed milliseconds for one source on a MacBook Pro with an Apple M4 Pro, using the optimized arm64 Swift renderer. Each row represents one second of input at that rate.

| Sample rate | Direct | Arena | Studio | Cinema |
| --- | ---: | ---: | ---: | ---: |
| 44.1 kHz | 0.11 | 0.10 | 4.02 | 4.00 |
| 48 kHz | 0.10 | 0.11 | 4.69 | 4.68 |
| 96 kHz | 0.23 | 0.23 | 17.25 | 17.82 |
| 192 kHz | 0.44 | 0.45 | 63.04 | 62.09 |

The benchmark uses two synthetic tones per channel, unity gain, 50% depth and 100% width. It measures 128-frame blocks, shortening the last block as needed. Each mode gets one warm-up pass followed by seven timed passes. Output checks run outside the timed interval.

Direct and Arena skip steady-state room processing. Studio and Cinema filter delayed copies of the input. At higher rates the renderer handles more samples per second and longer filters in samples. For everyday playback, 44.1 or 48 kHz gives the room processor considerably less work.

The timer measures offline processing only. A 4.69 ms result **does not mean 4.69 ms of listening delay**. This test excludes audio capture, output queues, device transport, interface rendering and initialization. It cannot predict peak callback time, battery drain, system CPU load or Linux performance.

## Reproduce on Apple Silicon

From the repository root with Xcode 26 or newer, run on an otherwise idle machine.

```sh
bash build.sh
swiftc -O Sources/Space.swift Sources/Reflection.swift Sources/EarData.swift Tests/Benchmark.swift -o build/bench
build/bench
```

## Verification

The macOS signal checks cover four sample rates, mode changes, independent streams, mute, reflection decay and peak bounds. The layout check exercises short and tall panels with up to 22 sources. The updater check exercises version selection, digest rejection, bundle validation and replacement.

```sh
swiftc -O Sources/Space.swift Sources/Reflection.swift Sources/EarData.swift Tests/Signal.swift -o build/check
build/check
for test in Fit WindowCheck Release; do
  swiftc -target arm64-apple-macos15.0 $(ls Sources/*.swift | grep -v /main.swift) Tests/$test.swift -o build/$test
  build/$test 0.9.0
done
python3 scripts/check-platforms.py
```

On Debian 12 x86-64 under emulation, two synthetic streams ran through isolated PipeWire and PulseAudio sessions. Muting the first reduced its peak to zero while the second stayed at 0.1665. Changing the second raised its peak to 0.1910 while the first stayed silent. Routing cleanup, X11 interface checks and portable update tests passed.

The Linux tests use a virtual output. Physical devices, native Wayland and Bazzite still need verification. For a useful performance report include the app version, platform, audio server, sample rate, connected source count, modes, output device and animation settings.
