# Start listening

Arcveil opens a seven-step setup guide on first use. Skip is always available, and **Settings → General → Setup guide** reopens it. The guide does not connect apps, change devices, grant permissions or install a driver automatically.

## macOS

Use the Apple Silicon download on macOS 15 or newer. Extract the ZIP, put Arcveil.app in Applications and open it. Current public builds are ad hoc signed and not notarized. macOS may require an explicit user approval to open downloaded software; do not disable system security protections. Source builds are described in [Build and run](ai-build-run.md).

Choose headphones or speakers under Output, or choose default input/output devices in Audio settings. Start at a comfortable physical volume. Play a source, expand Other apps if needed and press +. Allow Arcveil's system-audio recording request if you want to process it. If needed, review **System Settings → Privacy & Security → Screen & System Audio Recording**, then reconnect in Arcveil. See [Apple's permission guide](https://support.apple.com/guide/mac-help/control-access-screen-system-audio-recording-mchld6aa7d23/mac). Full Disk Access is not required.

## Linux

Download the x86-64 AppImage or portable archive for glibc 2.36+ desktops. Run it as your desktop user. The desktop must provide PipeWire with pipewire-pulse, or PulseAudio, and a working output. On Bazzite use Desktop Mode. On GNOME the mixer window works without a tray extension. Native Wayland rendering and glass depend on the desktop/compositor.

```sh
chmod +x Arcveil-x86_64.AppImage
./Arcveil-x86_64.AppImage
```

If AppImage mounting is unavailable, use the archive; keep its folder together:

```sh
tar -xzf Arcveil-x86_64.tar.gz
./Arcveil/AppRun
```

Check the release's SHA256SUMS before running. Start an app playing and press + beside its source. Native ALSA/JACK/PipeWire streams outside the Pulse interface may not be visible. Use each source's branch control for independent output selection.

## Try the optional surround test

[Preview the test step](../Art/SetupTest.png)

The guide includes a quiet rotating knock with Surround/Plain comparison. Use headphones at a comfortable device level. Stop, Back, Next or leaving the guide stops its test. This is generated test audio; check live capture status separately. The guide explains Direct, Native, Studio and Room, and includes a control-by-control reference. Each setting also has an info button in the main surround panel; General can hide or restore info buttons.

## Choose the input before the sound

- **Stereo / music:** ordinary music, browser playback and stereo apps. No virtual driver is needed on Mac.
- **Real 7.1:** only for sources actually sending separate speaker channels. See [Multichannel setup](multichannel.md). A stereo song does not gain independent rear tracks by selecting a larger device.
- **macOS Stereo fallback:** if an app isn't using its saved 7.1 device, Arcveil keeps processing its stereo output and reports that fact. It returns to the selected device when the app uses it.

The Listen test generates its own signal. It verifies the headphone renderer, not the live source's routing. Confirm the capture status and active channels as well.

## Choose the sound

Direct preserves the signal with mixer volume. Native preserves existing binaural cues. Studio renders a virtual front pair for stereo; Room adds a deeper ambience. Real multichannel sources use their individual speaker channels. Use one headphone renderer: keep already-binaural output on Native, or turn the source's headphone processing off before feeding discrete speakers.

Room and Decay are **per source**. Studio and Room retain separate custom tunings. Amount 0 removes the diffuse tail; 0–1 retains the fitted range and 1–2 adds a stronger wet-only tail. Decay is most obvious after a transient stops and does nothing to a tail whose amount is zero. No global Room control is installed.

Microphone gain at device level is shared. macOS does not provide Arcveil independent input gain for each app; use that app's input settings. Linux recording-stream controls can adjust supported active Pulse recording streams independently.

## Recover safely

Clear Solo, confirm the source output and choose Audio → Reconnect audio. Hidden sources still process; restore them under Source visibility. Bypass compares original processing at the same mixer volume and route. Pause or Quit releases routes, which can restore a louder original level. Lower the physical volume before troubleshooting. The [support guide](support.md) explains failures, limitations and reports.

## Reset one thing at a time

The arrow next to a surround slider restores only that value to the current mode’s factory value. The footer says Reset followed by the open group name; it restores that group only. Position, Height, Ears, Room and Tone do not reset each other. Volume, routing, input mode, pins and saved tuning libraries are unchanged. Studio and Room use their own reference values.
