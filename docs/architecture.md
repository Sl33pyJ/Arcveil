# Architecture and ownership

| Layer | macOS | Linux |
|---|---|---|
| Interface | SwiftUI views in AppKit menu-bar panel | Qt 5 Widgets window and desktop tray |
| Discovery | Core Audio processes/devices, parent-app identity resolution | pactl JSON and desktop process/app metadata |
| Capture | Per-process Core Audio tap, private aggregate | Per-app temporary Pulse sink and monitor |
| Rendering | Per-source Space/HeadRenderer | Separate per-source audio worker |
| Shared DSP | Core/Spatial.c and model.h | Same C source |
| Head data | Bundled KEMAR coefficients and notices | Same dataset |
| State | UserDefaults in user's app domain | QSettings in user's config directory |
| Updates | HTTPS GitHub release + SHA-256 + bundle checks | HTTPS GitHub release + SHA-256 + staged replacement |

Source Mix state owns volume, mute, input, output and tuning. Studio/Room custom settings remain separate. The macOS capture policy can use a stereo fallback without erasing a preferred virtual 7.1 input. Linux routes streams to its own selected-channel-count sink; the original source channel count still matters because server remixing is not discrete audio.

Setup is an interface flow, not an installer. It reads available state and explains opt-in actions. Completion is stored locally; Skip and Finish persist completion, and General reopens the guide. It does not collect setup telemetry or upload a report.

The shared C manager owns independent model state. Non-real-time preparation publishes a new model; the render thread crossfades it and retires old state for later reclamation. Swift keeps configuration off the audio callback. Linux workers isolate source rendering. UI timers are separate from audio clocks.

Public fixtures and generated marketing assets use sample data. The author's Design Lab and private build directory are deliberately outside the public tree. A private customization is not a distributable dependency.

The source targets macOS ARM64 and Linux C++ builds. Current downloadable Linux packages target x86-64 glibc 2.36+. OS permissions, sound-server interfaces, compositor behavior, Bluetooth profiles and physical latency require platform/device testing beyond synthetic CI.
