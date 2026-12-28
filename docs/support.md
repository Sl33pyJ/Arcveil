# Compatibility and recovery

Arcveil's current targets are Apple Silicon on macOS 15+ and x86-64 glibc Linux desktops using PipeWire's PulseAudio compatibility service or PulseAudio. A Linux desktop also needs a working output and a tray implementation to use the tray controls; the normal window remains available without a tray. AppImage support depends on the system runtime, so use the portable archive if needed. Other CPUs, musl-based distributions and every desktop/device combination are not yet verified.

On macOS, allow system audio recording when asked. Device-level microphone gain is shared by all applications; this is not independent per-app microphone processing. The current Mac download is ad hoc signed, not notarized. See the installation guide before opening it.

Native Liquid Glass is used on macOS 26+ with a current Apple SDK. Older macOS versions and older Swift build tools use the material background.

## First-run help

The first-run guide explains the active platform and can be reopened through General → Setup guide. It is skippable and does not change devices or connect sources automatically. Follow [Start here](getting-started.md) for permissions, audio-server requirements and input-mode selection.

## If audio stops or changes device

1. Open Settings → Audio → Audio status. Reconnect audio rebuilds linked routes and keeps pins, volume, mute, solo and output choices. A short gap is expected while routes reconnect.
2. If a selected external output is disconnected, reconnect it or choose an available output on that source. The pin remains saved while unavailable.
3. For discrete 7.1, the source must actually send multichannel audio to the selected virtual input. Stereo capture cannot recover discrete rear or height channels. Use Native for audio that already contains headphone spatial processing.
4. Pause mixing to release routes, or quit Arcveil. Original app volumes can then be louder; lower the physical output first if necessary.

Bypass spatial processing compares the original signal at the same mixer volume and routing. It retains saved modes and tuning so switching back restores them. It does not release routes.

## Themes

The collapsible library has All, Dark and Light filters. It contains 194 distinct choices: 131 dark and 63 light. Duplicate names and identical rendered palettes are excluded. Changing a theme keeps the library open for comparison. Existing custom colors remain saved.

## Saved tunings

Open a source's Studio or Room controls, expand Saved tunings and save a named sound. Applying a tuning changes only the listening mode and its headphone parameters. It does not change volume, mute, pins or devices. Copy library and Paste library transfer validated JSON between Mac and Linux. Paste keeps existing names and validates the whole incoming library before changing anything. Maximum: 64 tunings, 48 characters per name, 128 KiB per import.

## Reporting a problem

Use the GitHub bug template and include the app version, operating system, connection type, listening mode and repeatable steps. Settings → Audio → Copy report creates local diagnostic text without recording audio or including song titles or device identifiers. Review it before posting. The app does not upload it automatically.

Built-in speakers, different IEMs and individual ears can produce different perceived spatial results. Software tests check channel integrity, finite output, state isolation and routing; they do not prove a particular sense of immersion or measured device latency.
