![Arcveil · Ember 0.13.0 · Per-app audio for macOS and Linux](Art/Ember.svg)

<p align="center">
  <a href="https://github.com/Sl33pyJ/Arcveil/releases/download/v0.13.0/Arcveil-0.13.0-arm64.zip"><b>Download for Mac</b></a>　·　
  <a href="https://github.com/Sl33pyJ/Arcveil/releases/download/v0.13.0/Arcveil-x86_64.AppImage"><b>Linux AppImage</b></a>　·　
  <a href="https://github.com/Sl33pyJ/Arcveil/releases/download/v0.13.0/Arcveil-x86_64.tar.gz">Portable Linux</a>　·　
  <a href="https://github.com/Sl33pyJ/Arcveil/releases/download/v0.13.0/SHA256SUMS">Checksums</a>
</p>

**Turn down a browser, bring a vocal forward, or listen to one app on its own.** Arcveil keeps a separate mix for each linked app in your menu bar or desktop tray. Audio stays on your computer. No subscription or account required.

<table>
<tr>
<td width="49%" align="center"><img src="Art/Ember.gif" width="370" alt="Ember mixer opening, adjusting the mix and revealing appearance settings through the iris transition"></td>
<td valign="middle">

### A quieter way to control sound

<img src="Art/EmberTray.gif" width="43" alt="Animated helix tray icon">

**Watch the mix**<br>
Each app lights up its own volume fill. The rest of the track stays quiet. The output helix follows the combined activity.

**Keep your place**<br>
Switch between the mixer and settings with an iris transition. Open a source to fine-tune its room sound.

**Make it yours**<br>
Browse 194 distinct palettes, customize the colors and choose glass cards or a single surface. Adjust the tint, glow and motion independently.

**Travel light**<br>
Use compact mode, lower the icon refresh rate or switch animation off.

[Static mixer preview](Art/Preview.png) · [Appearance](Art/Appearance.png)

</td>
</tr>
</table>

*Demo rendered from the current public macOS UI with sample sources and audio levels. The iris sequence illustrates the app’s transition; it is not a frame-rate benchmark. Linux uses native Qt controls and desktop compositing.*

<p align="center"><a href="https://ko-fi.com/sl33pyt0ast"><img src="Art/Coffee.svg" width="480" alt="Fuel the next wave · Support sl33py_builds on Ko-fi · Buy me a coffee"></a></p>

## New in 0.13.0

- **First-run setup** — seven skippable steps tailored to macOS or Linux, available again in General.
- **Clear audio inputs** — Stereo / music and Real 7.1; macOS stereo fallback prevents an unused virtual input from blocking playback.
- **Per-source Room and Decay** — separate Studio/Room tunings and a stronger wet-only range above 1.0, with live preparation diagnostics.
- **Default devices** — choose the system microphone and listening output in Audio settings.
- **Compact controls** — grouped output and music controls, clearer source actions and visible keyboard focus.
- **Reproducible development** — environment checks, platform build recipes, isolated routing tests and an AI-agent handoff.

[Start here](docs/getting-started.md) · [Build and run / AI agents](docs/ai-build-run.md) · [Architecture](docs/architecture.md) · [Compatibility and recovery](docs/support.md)


**Measured headphone rendering, independent tuning and a rotating surround test.** The new shared core adapts Recall’s open-source renderer.

**Keep playback, input gain and your mix in one place.** The compact player uses a soft theme glow on its panel, title and controls. The output helix stays in the output card.

<p align="center">
<img src="Art/Player.png" width="43%" alt="macOS Ember mixer with compact music playback controls">
<img src="Art/AudioSettings.png" width="43%" alt="Music source selection and source visibility settings">
</p>

- **Microphones** — switch to Inputs in the mixer. macOS exposes shared device input gain and the apps using microphones. Linux also exposes independent recording-stream volume, mute and input selection.
- **Source visibility** — right-click a Mac source or use Hide on Linux. Audio settings can restore individual apps or hide the whole output list, including future sources. Hidden apps keep their current mix.
- **Music controls** — enable Music player in Audio settings. Choose a player or Automatic. Play, pause and available track controls target that player.

On macOS, Apple Music and Spotify use Automation. YouTube and YouTube Music work through Safari or Chrome tabs when JavaScript from Apple Events is enabled. Other apps need a supported control interface. On Linux, player support follows MPRIS, including supported browsers. A browser may expose several tabs as one player.

**Microphone levels differ by platform.** macOS device gain affects every app sharing that microphone. Independent per-app microphone gain requires a virtual input driver, which this release does not provide. Unsupported device gain controls are shown as unavailable. Arcveil does not record microphone audio.

[Controls and compatibility guide →](docs/controls.md) · [Support and recovery](docs/support.md) · [Contributing](CONTRIBUTING.md)

## Sound that stays yours

<table>
<tr><td width="50%"><img src="Art/Spatial.png" alt="Per-source listening modes and headphone controls"></td><td width="50%"><img src="Art/AudioStatus.png" alt="Local audio status with reconnect and copy report controls"></td></tr>
<tr><td><b>Shape one source.</b> Studio and Room tunings stay independent from your other apps.</td><td><b>Recover without rebuilding your mix.</b> Reconnect routes while keeping pins, volumes and outputs.</td></tr>
</table>

<details>
<summary><b>Save and share a sound tuning</b></summary>
<p align="center"><img src="Art/SavedTunings.png" width="390" alt="Saved tuning library with portable copy and paste controls"></p>
Sound only. Applying a tuning leaves volume, mute and output choices unchanged.
</details>

## Theme library

Browse 194 distinct palettes in one collapsible library in Style settings. Filter **All / Dark / Light**, search by name and preview the colors before selecting. The library stays open while you try colors. Collapse it when finished to leave only the selected name visible. Both dark and light palettes update text, sliders, glow and controls together.

<p align="center">
<img src="Art/ThemeLibrary.png" width="38%" alt="Searchable theme library in a dark palette">
<img src="Art/LightTheme.png" width="38%" alt="Light theme with coordinated text and controls">
</p>

Open desktop apps now appear before playback, ready to link and configure. Saved levels apply when Arcveil attaches their audio streams. Custom colors has a Back control, and normal menu-bar opening always returns to the main mixer.

## A guided first start

Seven short steps explain your platform's devices, capture access, first source and optional 7.1. Skip at any time or reopen the guide in General. Nothing is routed or installed automatically.

<p align="center">
<img src="Art/Setup.png" width="43%" alt="macOS first-run guide with a skippable setup flow">
<img src="Art/LinuxSetup.png" width="43%" alt="Linux first-run guide for a desktop audio session">
</p>

## First listen

| Platform | Getting started |
| --- | --- |
| **macOS 15+** · Apple Silicon | Unzip and move Arcveil into Applications. Quit other process-tap mixers. Allow system audio capture when prompted. This build is ad hoc signed and unnotarized, so macOS may block it. |
| **Linux preview** · x86-64 | Use a glibc 2.36+ desktop with PipeWire and pipewire-pulse, or PulseAudio. Make the AppImage executable or extract the portable archive and run Arcveil/AppRun. [Linux setup and troubleshooting](linux/README.md) |

1. Start playback in two apps. Click **+** beside each source you want to control. Browser tabs may share a source.
2. Keep the browser on **Direct** and try **Studio** on your music player. Open its tuning controls and compare with Direct at the same volume.
3. **Solo** isolates one linked app. **Disconnect** forgets its link. **Pause** releases all routes and can restore louder app volumes.

## Choose a sound per source

| Mode | What you hear |
| --- | --- |
| **Direct** | Original stereo with mixer gain. Use it as your reference. |
| **Native** | Preserves an app’s existing binaural surround, including Recall’s output. Skips additional spatial processing. |
| **Studio** | Measured HRTF virtual speakers with the reference fitted room. |
| **Room** | The same renderer with a longer room tail, adjustable per source. |

### Measured headphone surround

Arcveil now adapts [Recall’s open-source surround renderer](https://github.com/AsherJN/recall/blob/main/scripts/surround_model.h), contributed by SteamDriver’s @Seglats. It combines measured KEMAR head responses, ear timing and level differences, minimum-phase filters and a feedback delay network. Position, height, ear cues, room decay and tone are independently adjustable for each source. A quiet rotating knock test lets you compare Surround and Plain without changing your system volume.

**Choose Stereo / music or Real 7.1 per source.** Stereo capture works automatically. On macOS, stereo fallback keeps processing active when a saved virtual 7.1 device is not being used, and returns to it when the source selects it. **Discrete 7.1 input is now available per source.** On macOS, enable it in the source drawer and send that app to an installed 8-channel or 16-channel virtual device. Arcveil preserves the device stream and renders the first eight channels to your selected physical output. Your existing stereo sources keep their own routes. On Linux, enabling it creates an eight-channel app sink. The source must actually send 7.1; stereo remains stereo and sound-server remixing is not discrete surround.

[7.1 setup and live-test details](docs/multichannel.md). Direct and Native fold multichannel input to stereo. Studio and Room render the individual speakers through HRTFs. Already-binaural output should use Native with discrete input disabled. This is not an Atmos decoder and cannot guarantee identical perception for every listener.

[Renderer attribution and implementation notes](Core/NOTICE.txt)

## Performance

**One second of stereo audio at 48 kHz** took the following median processing time on an Apple M4 Pro. Lower is faster.

| Direct | Native | Studio | Room |
| ---: | ---: | ---: | ---: |
| 0.12 ms | 0.12 ms | 3.58 ms | 3.46 ms |

These are offline renderer timings for one source in an optimized macOS build. They exclude capture, playback, drawing and scheduling. They do **not** measure total CPU usage or device latency.

- **macOS** uses Core Audio process taps without a virtual driver. Energy saver caps the animated icon at six updates per second.
- **Linux** uses one temporary stereo output and a 48 kHz processing worker per linked app. Extra routes add buffering and work. Exclusive ALSA and JACK clients may be unavailable.
- **Both** let you turn off reactive glow and animation without changing the mix.

[See all four sample rates, test results and reproduction steps →](docs/performance.md)

## On the desktop

<p align="center">
<img src="Art/Linux.png" width="43%" alt="Linux mixer with two test streams">
<img src="Art/LinuxSettings.png" width="43%" alt="Linux Ember appearance controls">
</p>

Open [Settings → General](Art/Updates.png) to check stable GitHub releases manually, daily, weekly, every two weeks or monthly. You choose when to install. Linux portable updates require Python 3 and write access.

## Build from source

On Apple Silicon, use Xcode 26 or newer. No third-party Swift packages are needed.

```sh
bash build.sh
open build/Arcveil.app
```

For a complete reproducible workflow, start with the [developer and AI-agent handoff](docs/ai-build-run.md), [architecture](docs/architecture.md) and `bash scripts/doctor.sh`. For Linux, follow the [C++17 and Qt build guide](linux/README.md#build-from-the-repository-root). See [verification](docs/performance.md) for audio, update and platform checks.

---

Made by **sl33py_builds**　·　[Support on Ko-fi](https://ko-fi.com/sl33pyt0ast)　·　[Release notes](https://github.com/Sl33pyJ/Arcveil/releases)　·　[GPLv3](LICENSE)

Measured responses from [Bill Gardner and Keith Martin’s KEMAR data](https://sound.media.mit.edu/resources/KEMAR.html), copyright 1994 MIT Media Laboratory. See [NOTICE](NOTICE).
