![Arcveil · Ember 0.8.0 · Per-app audio for macOS and Linux](Art/Ember.svg)

<p align="center">
  <a href="https://github.com/Sl33pyJ/Arcveil/releases/download/v0.8.0/Arcveil-0.8.0-arm64.zip"><b>Download for Mac</b></a>　·　
  <a href="https://github.com/Sl33pyJ/Arcveil/releases/download/v0.8.0/Arcveil-x86_64.AppImage"><b>Linux AppImage</b></a>　·　
  <a href="https://github.com/Sl33pyJ/Arcveil/releases/download/v0.8.0/Arcveil-x86_64.tar.gz">Portable Linux</a>　·　
  <a href="https://github.com/Sl33pyJ/Arcveil/releases/download/v0.8.0/SHA256SUMS">Checksums</a>
</p>

**Turn down a browser, bring a vocal forward, or listen to one app on its own.** Arcveil keeps a separate mix for each linked app in your menu bar or desktop tray. Audio stays on your computer. No subscription or account required.

<table>
<tr>
<td width="49%" align="center"><img src="Art/Ember.gif" width="370" alt="Ember mixer opening, adjusting the mix and revealing appearance settings through the iris transition"></td>
<td valign="middle">

### Inside Ember

<img src="Art/EmberTray.gif" width="43" alt="Animated helix tray icon">

**Watch the mix**<br>
Each app lights up its own volume fill. The rest of the track stays quiet. The output helix follows the combined activity.

**Keep your place**<br>
Switch between the mixer and settings with an iris transition. Open a source to fine-tune its room sound.

**Make it yours**<br>
Pick from ten palettes, customize the colors and choose glass cards or a single surface. Adjust the tint, glow and motion independently.

**Travel light**<br>
Use compact mode, lower the icon refresh rate or switch animation off.

[Static mixer preview](Art/Preview.png) · [Appearance](Art/Appearance.png)

</td>
</tr>
</table>

*The animation uses the macOS interface with simulated audio levels. Linux uses native Qt controls and desktop compositing.*

## First listen

| Platform | Getting started |
| --- | --- |
| **macOS 15+** · Apple Silicon | Unzip and move Arcveil into Applications. Quit other process-tap mixers. Allow system audio capture when prompted. This build is ad hoc signed and unnotarized, so macOS may block it. |
| **Linux preview** · x86-64 | Use a glibc 2.36+ desktop with PipeWire and pipewire-pulse, or PulseAudio. Make the AppImage executable or extract the portable archive and run Arcveil/AppRun. [Linux setup and troubleshooting](linux/README.md) |

1. Start playback in two apps. Click **+** beside each source you want to control. Browser tabs may share a source.
2. Keep the browser on **Direct** and try **Studio** on your music player. Raise depth gradually while listening to a centered voice.
3. **Solo** isolates one linked app. **Disconnect** forgets its link. **Pause** releases all routes and can restore louder app volumes.

## Choose a sound per source

| Mode | What you hear |
| --- | --- |
| **Direct** | Original stereo with mixer gain. Use it as your reference. |
| **Arena** | Preserves timing and existing spatial cues in binaural recordings. Like Direct, it skips the room processor. |
| **Studio** | Short, filtered wall reflections with a focused center. Adjust depth and width separately. |
| **Cinema** | A larger sense of space with stronger side reflections. |

Studio and Cinema mix the original stereo signal with three mirrored pairs of measured ear responses. The reflections arrive once, without a feedback loop. This is a stereo effect for headphones. It cannot decode Atmos or restore missing surround channels.

## Performance

**One second of stereo audio at 48 kHz** took the following median processing time on an Apple M4 Pro. Lower is faster.

| Direct | Arena | Studio | Cinema |
| ---: | ---: | ---: | ---: |
| 0.10 ms | 0.11 ms | 4.69 ms | 4.68 ms |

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

For Linux, follow the [C++17 and Qt build guide](linux/README.md#build-from-the-repository-root). See [verification](docs/performance.md) for audio, update and platform checks.

---

Made by **sl33py_builds**　·　[Support on Ko-fi](https://ko-fi.com/sl33pyt0ast)　·　[Release notes](https://github.com/Sl33pyJ/Arcveil/releases)　·　[GPLv3](LICENSE)

Measured responses from [Bill Gardner and Keith Martin’s KEMAR data](https://sound.media.mit.edu/resources/KEMAR.html), copyright 1994 MIT Media Laboratory. See [NOTICE](NOTICE).
