# Build, run and verify Arcveil — developer and AI-agent handoff

Read `AGENTS.md` and `CONTRIBUTING.md` first. Work from the public tree. Never import the author's private installed app, preferences, Design Lab, media, credentials or local caches. Preserve GPL and third-party notices. Do not promise universal hardware support or subjective immersion based on a successful compile.

## Obtain and inspect

```sh
git clone https://github.com/Sl33pyJ/Arcveil.git
cd Arcveil
git status --short
bash scripts/doctor.sh
```

The doctor is read-only. Missing build tools are reported separately from an unavailable runtime audio server. Install dependencies through your platform's supported package manager; no dependency installer is executed by Arcveil.

## macOS source build

Supported target: Apple Silicon, macOS 15+, Swift 6 with a compatible Apple SDK, clang, iconutil, codesign and Python 3. Xcode or Apple's current Command Line Tools supplies the compiler/SDK; `xcrun --show-sdk-path` must succeed. Build on a Mac; Linux cannot build the AppKit application.

```sh
bash build.sh
open build/Arcveil.app
bash scripts/test-macos.sh
```

`build.sh` compiles the shared C DSP, packages coefficients/themes/notices, compiles SwiftUI/AppKit, creates the icon, ad hoc signs the bundle and produces the versioned ARM64 ZIP. A newer SDK can use native macOS 26 glass; older SDKs use the material fallback. The build does not provide Developer ID signing/notarization. Do not weaken Gatekeeper or pre-approve privacy prompts for another user.

Local source and downloaded releases use the same bundle identifier. Quit another Arcveil copy before running yours to avoid two mixers capturing the same app. First linking a source requires the user's system-audio recording approval. An unattended CI job cannot prove that the user's privacy approval or physical output works.

The normal automated suite includes product controls, capture fallback/persistence, buffer layouts, onboarding layout, Room/Decay updates, signal bounds and tail recovery. Live hardware checks are opt-in: SurroundPreviewLive emits a quiet generated test on the selected physical output; MusicCaptureLive and RoomMusicLive require already-playing authorized Music material and no competing mixer. They inspect signal totals, not saved audio. Do not put these in unattended CI or start a user's media without authorization.

## Linux source build

Requires C++17, make, pkg-config, Python 3, Qt 5 Widgets/Concurrent/D-Bus, libpulse development files and pactl with JSON support. The runtime server is PipeWire + pipewire-pulse or PulseAudio. A compiler alone does not provide a desktop audio session.

Debian 12 / Ubuntu development environment:

```sh
sudo apt-get update
sudo apt-get install g++ make pkg-config python3 qtbase5-dev qtwayland5 libpulse-dev pulseaudio-utils
make -C linux arcveil
./linux/arcveil
```

On Arch the equivalent development components are base-devel, pkgconf, python, qt5-base, qt5-wayland and libpulse. Fedora uses gcc-c++, make, pkgconf-pkg-config, python3, qt5-qtbase-devel, Qt 5 Wayland support and pulseaudio-libs-devel/pulseaudio-utils. Check your distribution's package names before installing; do not replace a working desktop audio server to build this app.

On immutable desktops such as Bazzite, prefer the release packages for use. For development, a Debian Distrobox/container can supply the toolchain without modifying the host OS; GUI/audio access still depends on the container integration. Follow [Bazzite's Distrobox guidance](https://docs.bazzite.gg/Installing_and_Managing_Software/Distrobox/). The x86-64 release does not run on ARM or musl simply because the source is portable.

## Isolated Linux verification

Use a disposable non-root test user and private server, not the user's desktop audio session. Debian test dependencies include D-Bus, PipeWire, pipewire-pulse, WirePlumber, PulseAudio, Xvfb, xauth, xdotool, DejaVu Sans, python3-dbus and python3-gi.

```sh
make -C linux test tuning-test multichannel-test utility-test
cd linux
bash tests/session.sh python3 tests/routing.py ./route-test --eight
SERVER=pulse bash tests/session.sh python3 tests/routing.py ./route-test --eight
QT_QPA_PLATFORM=offscreen bash tests/session.sh ./utility-test --setup
QT_QPA_PLATFORM=offscreen bash tests/session.sh ./utility-test --prepared
bash tests/session.sh python3 tests/routing.py xvfb-run -a /usr/bin/python3 tests/utilities.py --ui
bash tests/session.sh ./multichannel-test
python3 tests/update_test.py --fixtures
cd ..
python3 scripts/check-platforms.py
```

`session.sh` intentionally isolates the test user's runtime/home and starts disposable audio services. Do not source it into an interactive desktop shell. Passing a synthetic eight-channel test establishes routing and channel differences, not that a game sends real 7.1 or that every listener hears the same scene.

## Packaging

Run `bash linux/package.sh` inside Debian 12 with the runtime plugin/library dependencies available. For an AppImage also install squashfs-tools and provide an absolute `RUNTIME` path to a verified AppImage type-2 runtime for the CPU. The script makes the archive as well and records bundled-library notices and versions. Do not use a private installed app as release input.

For Mac, use the ZIP from `build.sh`. Verify `codesign --verify --deep --strict build/Arcveil.app`. Run the release staging test with the actual version; it checks digest rejection, bundle identity and swap behavior. Generate SHA-256 checksums for the exact downloadable packages, inspect their contents, publish Mac and Linux together, then verify GitHub's uploaded asset digests and latest-release endpoint.

## AI-agent working contract

1. Record OS, CPU, compiler/SDK, audio server, revision and starting worktree state.
2. Reproduce the actual fault. Distinguish generated test audio, captured stereo, discrete channels and already-binaural audio.
3. Keep DSP callbacks allocation-, lock-, file-, network- and logging-free. Keep each source independent.
4. Implement equivalent public behavior on both platforms. Report OS-specific differences rather than silently pretending parity.
5. Keep defaults portable and setup skippable. Do not grant permissions, change devices or install integrations without an explicit user action/authorization.
6. Test state retention, device loss, startup, upgrade, keyboard focus, reduced effects and small windows—not only the happy path.
7. Refresh public screenshots with synthetic fixtures only. Do not publish user media, routes, account names, diagnostics or Design Lab.
8. Check staged changes, package contents, licenses, privacy and update integrity. Publish only when the owner authorizes it.
9. Report exact commands/results and untested hardware/desktop combinations. Never replace those limits with “perfect everywhere.”

See [Architecture](architecture.md), [Setup](getting-started.md), [Recovery](support.md) and [7.1 details](multichannel.md).
