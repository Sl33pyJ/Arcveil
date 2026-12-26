# Microphones and music

## Microphone inputs

Use the Mic button beside Sources to open Inputs. Spatial effects and output playback controls apply to output sources only.

On macOS each slider changes that device’s shared input gain. The microphone button sets gain to zero and restores the previous level when pressed again. Devices with fixed gain show an explanation. The list below identifies applications actively using an input. Adjust independent app gains inside those applications. This build has no virtual microphone driver.

On Linux the upper sliders change device gain. The lower sliders and mute buttons affect individual recording streams. The Input selector moves that stream to another source. Controls appear while a call or recording is active. PipeWire must expose it through pipewire-pulse, or it must use PulseAudio.

## Music controls

Open Settings → Audio, enable Music player and choose a source. Automatic uses a playing supported player first and otherwise a paused one. Playback remains independent of the output mixer gain.

macOS supports Apple Music, Spotify and YouTube or YouTube Music tabs in Safari and Google Chrome. Allow Automation if requested. Browser control requires JavaScript from Apple Events in that browser’s developer menu. Arcveil searches eligible YouTube tabs and validates the same tab URL again before play/pause. Track skipping is available for Apple Music and Spotify. Each browser source uses the first eligible YouTube tab it finds, so choose a separate browser for a separate session when necessary. Other websites and native players without a supported interface cannot be controlled by this release.

Linux uses MPRIS over the local D-Bus session. Play, pause, previous and next respect the capabilities reported by that player. Select a specific player to keep another playing source untouched. Some browsers expose multiple tabs through one MPRIS service. Stopped or unavailable players show no active controls.

The music panel uses a slow glow while playing. Its icon stays still. Glow effects and Animations in Style control the effect. The panel’s animation does not represent a beat measurement. Metadata polling runs only while the widget is displayed on macOS, and while the window is visible on Linux.

## Theme library

Open Settings → Style → Theme library. All 197 palettes share this collapsible library on both platforms. Search by name and tap between palettes while the library stays open. Collapse it when finished. The selected name remains visible. Custom colors can be adjusted further.

## Source visibility

Right-click an output source on macOS to hide it. Linux has a Hide control on each card. Open Settings → Audio to restore individual sources or Show all. Show output sources hides the entire list, including apps opened later. Hidden sources keep their routing, gain, mute and processing settings.

## Verification

macOS tests cover hidden-source persistence, device gain read/write at its existing value, screen fit and targeted Apple Music play/pause. Linux tests use two synthetic recording streams and two mock MPRIS players. They verify independent gain and mute, targeted playback, source hiding without route removal, restoration and cleanup. Live Spotify, browser Automation, native Wayland and physical Linux microphone hardware still need verification.

From the repository root on Apple Silicon, run the following with Xcode 26 or newer. The optional music-controls check briefly toggles Apple Music and restores its starting state.

```sh
swiftc -target arm64-apple-macos15.0 $(ls Sources/*.swift | grep -v /main.swift) Tests/UtilityCheck.swift -o build/utility-test
build/utility-test
build/utility-test --music-controls
```

See the [Linux verification guide](../linux/README.md#verification) for the isolated Linux tests.


## Prepare an open app

Open desktop applications can appear before playback. Link the app with +, then set its level. Arcveil keeps this mix ready and attaches processing when an audio stream appears. Until that stream is available, no audio route is created. Stream discovery and attachment are asynchronous, so a newly created stream can briefly play at its original level.

macOS lists regular running applications. Linux matches running processes to installed desktop entries, including Flatpak entries with explicit commands and Snap entries. Apps with unusual launchers may appear only after creating an audio stream.

A normal menu-bar or tray opening returns to the main mixer. The right-click Settings shortcut opens settings directly. Custom colors provides Back to return to Appearance.
