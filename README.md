<div align="center">

<img src="Art/Mark.png" width="104" alt="Arcveil helix icon">

# Arcveil

**Keep the game in focus. Give your music a room.**

A per-app spatial audio mixer for Apple Silicon Macs and Linux desktops, made by **sl33py_builds**.

[Download for Mac](https://github.com/Sl33pyJ/Arcveil/releases/download/v0.7.0/Arcveil-0.7.0-arm64.zip) · [Linux preview](https://github.com/Sl33pyJ/Arcveil/releases/tag/v0.7.0) · [Report an issue](https://github.com/Sl33pyJ/Arcveil/issues) · [Support development](https://ko-fi.com/sl33pyt0ast)

<img src="Art/Preview.png" width="390" alt="Arcveil mixer with Arena on a game and Studio on music">

<sub>Rendered from the app with example sources and levels.</sub>

</div>

## Linux preview

[Download the x86-64 AppImage](https://github.com/Sl33pyJ/Arcveil/releases/download/v0.7.0/Arcveil-x86_64.AppImage) · [Portable archive](https://github.com/Sl33pyJ/Arcveil/releases/download/v0.7.0/Arcveil-x86_64.tar.gz) · [Setup, testing and limitations](linux/README.md)

Link apps independently on PipeWire with pipewire-pulse or PulseAudio. Choose Direct, Arena, Studio or Cinema per source. Watch the filled volume tracks glow with playback, solo a source, and customize the tray, colors and layout. The Linux preview targets modern glibc desktops. Use Desktop Mode on Bazzite.

<img src="Art/Linux.png" width="350" alt="Linux mixer with two test streams"> <img src="Art/LinuxSettings.png" width="350" alt="Linux theme and transparency controls">

## Stay current

Open **Settings → General → Updates**. Arcveil checks the latest stable GitHub release weekly while running. Choose manual, daily, weekly, every two weeks or every 30 days. Checks contact GitHub. Audio stays local. Select **Check now** to check immediately. When available, choose **Install update**, then quit and reopen. Installation requires a writable application location. Downloads are checked against GitHub’s SHA-256 asset digest. Older versions require a one-time manual download.

<img src="Art/Updates.png" width="330" alt="Update settings on macOS">

## Choose your glass on macOS

Open the gear to switch between Glass cards and Single surface, adjust menu transparency (right makes it clearer), or hide the output header in compact mode. Choose Neon Drift, Arcveil, Gruvbox, Catppuccin Mocha, Nord, Dracula, Tokyo Night, Solarized Dark or Rosé Pine. Native Liquid Glass requires macOS 26 or newer. Earlier versions use a translucent material. macOS Reduce Transparency overrides the slider. Focus a slider and use the arrow keys for one-percent steps.

<img src="Art/Appearance.png" width="350" alt="Neon Drift appearance settings">

Each source lights up its own volume slider as sound plays. The thumb stays at the volume you selected. The unfilled track stays dim. Toggle **Reactive volume glow** in Menu on Mac or Tray on Linux.

In **Style → Custom**, choose an element and use RGB sliders or a six-digit hex value. You can customize 16 colors, including the two DNA strands, their bloom, slider fill, reactive glow and sound modes. Choosing a preset disables the overrides. Return to Custom and choose **Use custom** to reapply them.

In **Style**, toggle compact mode, glow and animation independently. **Audio** sets the mode, volume and room controls for newly linked apps. Existing mixes keep their own settings. **Menu** controls the menu bar icon and volume glow. The coffee shortcut stays in the header. **General** includes login startup, the Show info buttons switch, keyboard help, release links and Quit.

Right-click or Control-click the menu bar icon for the mixer, Settings, pause or resume, Clear Solo when active, compact mode and Quit. Pausing returns playback to macOS, so muted apps can become audible.

<img src="Art/Helix.gif" width="112" alt="Helix with simulated pulses">

Enable **Menu → Live audio icon** to put the mixer’s double helix in the menu bar. The default **Pulse** style follows the same audio as the mixer, compact header and Settings. White strands widen with louder sounds. Each accent sends a wave of theme color along them, then the strands settle back to white in silence. Choose **Helix** for continuous color. Choose **Bars** for a five-bar level history. All three styles use existing audio taps, return to your chosen symbol in silence and respect macOS Reduce Motion. Energy saver limits updates to 6 per second. The live icon starts off to save power. Pick the DNA idle icon and turn off Live audio icon for a still helix.

## One output, separate mixes

Connect the apps you want to control. Set volume, mute or solo a source, and change its listening mode while audio plays. Arcveil follows the default macOS output and remembers mix settings locally. The header shows playback activity and the gear opens compact mode and quick help.

| Mode | Best for | Processing |
| --- | --- | --- |
| Direct | Reference listening | Mixer gain with peak protection |
| Arena | Games with built-in headphone positioning | Same direct signal path to preserve timing |
| Studio | Music and dialogue | Short, filtered reflections with adjustable depth and stereo width |
| Cinema | Films and stereo soundtracks | Stronger wall reflections and wider sides |

Studio and Cinema keep the direct signal and send a band-limited copy through three mirrored pairs of measured ear responses. The reflected sound arrives after the original, with no feedback loop. This is a stereo room effect. It cannot decode Atmos or reconstruct missing game object positions.

## First listen on macOS

1. Download the ZIP, extract it and move Arcveil into Applications. Requires Apple Silicon and macOS 15 or newer. This early build is ad hoc signed and unnotarized. macOS may block the downloaded build. You can also build from source below.
2. Quit other process-tap mixers. Start playback, click the Arcveil icon in the menu bar and use **+** beside each source. Allow system audio capture when macOS asks.
3. For a game with its own headphone renderer, select **Arena**. For a music player, try **Studio** at 35% volume and 40% depth. Adjust to taste.
4. The headphone button solos among connected sources. The link button releases one source. Pause releases all routes to macOS, which restores their original app volumes. Connected sources with stable app IDs automatically rejoin during playback. Disconnect to forget an app.

## Mac preview release

The first build targets stereo floating-point output. Some browser processes may appear under a helper name and multiple tabs can share a source. The mixer does not record audio to disk or send it over the network. The app uses Core Audio process taps without a virtual driver.

Offline tests cover 44.1, 48, 96 and 192 kHz, direct timing, independent processing, block sizes, reflection decay, mute and peak bounds. On a MacBook Pro, simultaneous Safari and IINA playback passed an in-process comparison of the input and rendered samples. Each Direct stream remained unchanged when switching the other stream. This checks digital processing. Perceived localization, device latency and game compatibility depend on your setup.

## Build and test on macOS

Use the Swift compiler and macOS SDK from Xcode 26 or newer. No third-party packages are required.

```sh
bash build.sh
open build/Arcveil.app
swiftc -O Sources/Space.swift Sources/Reflection.swift Sources/EarData.swift Tests/Signal.swift -o build/check
build/check
swiftc -target arm64-apple-macos15.0 $(ls Sources/*.swift | grep -v /main.swift) Tests/Release.swift -o build/release-test
build/release-test 0.7.0
python3 scripts/check-platforms.py
```

## Credits

Arcveil source is released under [GPLv3](LICENSE). The measured responses come from [Bill Gardner and Keith Martin’s KEMAR data](https://sound.media.mit.edu/resources/KEMAR.html), copyright 1994 MIT Media Laboratory. See [NOTICE](NOTICE).
