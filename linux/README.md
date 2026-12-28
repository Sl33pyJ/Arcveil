# Arcveil for Linux

A per-app stereo mixer for Linux desktops. Built in C++17 and Qt with a separate audio worker for each linked app. No Apple frameworks, Swift runtime, subscription or account required.

![Two test streams with Studio enabled](../Art/Linux.png)
![Appearance controls](../Art/LinuxSettings.png)

## Install

[Download the x86-64 build](https://github.com/Sl33pyJ/Arcveil/releases/tag/v0.13.0) for a modern glibc desktop (2.36 or newer). Use Desktop Mode on Bazzite. Start with **Arcveil-x86_64.AppImage**. Keep the file in a permanent location if using Launch at login.

```sh
chmod +x Arcveil-x86_64.AppImage
./Arcveil-x86_64.AppImage
```

If mounting AppImages is disabled, download **Arcveil-x86_64.tar.gz** instead. Keep the extracted folder together.

```sh
tar -xzf Arcveil-x86_64.tar.gz
./Arcveil/AppRun
```

Run as your desktop user. The desktop supplies its graphics driver, fonts and a running **PipeWire with pipewire-pulse** or **PulseAudio** server. The bundles include pactl and Qt's X11 and Wayland plugins. If the desktop has no system tray, use the mixer window. To verify both downloads with the release checksum file, run `sha256sum --ignore-missing -c SHA256SUMS` in the same directory.

A skippable first-run guide opens automatically and can be reopened in General. See [Start here](../docs/getting-started.md) and [Build / AI-agent instructions](../docs/ai-build-run.md).

## First listen

1. Select your normal headphones or speakers as the system output and start two apps playing. Start with a comfortable system volume. Releasing a source restores its original routing and can increase its volume.
2. Click **+** on each source. Arcveil remembers links and mix settings. Each app's streams share a card when they report the same application ID.
3. Choose **Direct** for clean stereo with volume control, **Native** to preserve existing binaural cues, **Studio** for measured virtual speakers or **Room** for a longer tail. Open Position, Height, Ears, Room and Tone controls to tune each source. Listen plays a quiet rotating knock with Surround/Plain comparison. Stereo / music captures two channels. Real 7.1 creates an eight-channel sink, but the source must actually supply those channels; server remixing is not discrete rear information.
4. **S** solos among linked apps only. Click again to clear. **Mute** affects that source. **−** disconnects and forgets its link. The pause button releases routing for all linked apps. **Ctrl+Q** quits.
5. The gear opens Style, Audio, Tray and General. Audio defaults apply to new sources. Disable animations or enable Energy saver to reduce tray updates. Transparency affects the window and depends on desktop compositing.

## Microphones, music and visibility

The Mic button shows input devices and apps actively recording. Device gain affects all users of an input. Recording-stream gain and mute affect that app’s stream only. Use the Input selector to change a recording stream’s microphone. Monitors used by Arcveil’s output processor are excluded.

In Audio settings, enable Music player and select a player or Automatic. Controls use the desktop session’s MPRIS service. Supported Spotify clients and browsers can provide track information and playback control. Browser tabs may share a service. Arcveil controls the chosen service, never a global media key.

Hide removes a source’s card while keeping its mix active. Audio settings can restore hidden apps or hide the entire output source list, including apps opened later.

## Updates

Open **Settings → General** to choose a check interval or check now. The portable builds use system Python 3 and HTTPS to check the latest stable GitHub release. Install updates explicitly, then quit and reopen. AppImage updates replace the file in place. Archive updates swap the entire Arcveil folder and leave the old folder beside it as a backup. Keep personal files outside this folder. Both formats need write access. Update source builds from Git.

## How it works

The mixer reads the [PulseAudio-compatible server](https://docs.pipewire.org/page_protocol_pulse.html) through pactl. Each link creates a temporary [virtual app output](https://docs.pipewire.org/page_pulse_module_null_sink.html). Its monitor feeds a 48 kHz float processor that plays to the system default output. Arcveil moves the selected streams and restores their previous destinations on release. It does not install persistent server rules.

Stereo sources use front-pair virtualization; discrete 7.1 sources can supply separate rear and side channels. Arcveil cannot recover those channels from a stereo mix. Native PipeWire streams outside the Pulse interface, exclusive ALSA and JACK clients may be invisible or refuse moves. Each worker adds buffering and processing cost. Device latency needs testing on your hardware. Keep your real output selected. If a forced kill leaves an app silent, use the desktop audio mixer to move it back to your real output and log out and back in to clear temporary modules.

## Build from the repository root

Install a C++17 compiler, make, pkg-config, Python 3, Qt 5 Widgets, Concurrent and D-Bus development files, libpulse development files and pactl with JSON support. Install the Qt Wayland plugin for native Wayland. On Debian 12 the build and runtime packages are `g++ make pkg-config python3 qtbase5-dev qtwayland5 libpulse-dev pulseaudio-utils`.

```sh
make -C linux
make -C linux test
./linux/arcveil
```

Python reads the shared KEMAR coefficients in `Sources/EarData.swift` at build time. See [NOTICE](../NOTICE). For a portable directory use `bash linux/package.sh` on Debian 12. To also build an AppImage, install squashfs-tools and supply an absolute path to a verified [type-2 runtime](https://github.com/AppImage/type2-runtime) matching the target CPU in `RUNTIME`. The bundles contain Debian package versions and notices under `licenses/`.

## Verification

[Discrete 7.1 setup and channel tests](../docs/multichannel.md). Physical output sliders now appear above app sources. Each source has a hide control beside its link button.

Run the following as a non-root test user in a disposable Linux environment with D-Bus, PipeWire, WirePlumber, pipewire-pulse, PulseAudio, pacat, Xvfb, xauth, xdotool and DejaVu Sans. The utility tests additionally use Debian packages python3-dbus and python3-gi to provide two mock MPRIS players. The GUI check expects a 1× X11 desktop. The scripts start isolated servers with a dummy output.

```sh
cd linux
bash tests/session.sh python3 tests/routing.py
SERVER=pulse bash tests/session.sh python3 tests/routing.py
bash tests/session.sh python3 tests/routing.py xvfb-run -a bash tests/gui.sh
QT_QPA_PLATFORM=offscreen bash tests/session.sh /usr/bin/python3 tests/utilities.py
SERVER=pulse QT_QPA_PLATFORM=offscreen bash tests/session.sh /usr/bin/python3 tests/utilities.py
```

Preview checks used Debian 12 on emulated x86-64, synthetic streams and a virtual X11 display. The extracted bundle also passed offscreen startup checks in Arch and Fedora 43 containers. Bazzite, native Wayland, end-to-end latency and physical audio devices remain unverified. Report issues with your distro, desktop, sound server and affected app.
