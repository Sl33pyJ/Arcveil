# Discrete 7.1 input

Arcveil receives separate front, center, LFE, rear and side channels and applies the shared headphone renderer before stereo playback. It does not derive these channels from stereo. The source must provide them.

## Stereo music and recovery

Use **Stereo / music** for normal Music, browser, voice-chat and stereo game output. Studio and Room process the virtual front pair; they do not invent independent rear tracks. Keep already-binaural game audio on Native.

On macOS, **Stereo fallback** defaults on for a saved 7.1 input. If that app is not outputting to the selected virtual device, Arcveil captures its stereo mix instead and displays **Stereo active · 7.1 input not in use**. The preferred 7.1 device is retained, and capture returns to it when the source uses it. Disable fallback only when you want strict 7.1 routing and a visible setup warning instead of stereo recovery. A surround test is generated separately and does not prove that the app is sending 7.1.

Studio and Room remember separate custom tunings. The Room amount controls the diffuse reverb tail, not channel count. Decay is most obvious after a transient stops and has no effect with Room amount at zero.

## macOS

1. Install BlackHole 16ch or use a compatible virtual device with one interleaved Float32 stream of at least eight channels. 48 kHz is a useful starting point. Core Audio handles input/output clock conversion; Arcveil renders at the aggregate’s actual rate. A 48 kHz input to a 44.1 kHz output was tested.
2. Link the source, open its sound drawer and choose **Audio input → Real 7.1**. Arcveil prepares eight speaker labels on the virtual device and marks its extra channels unused. The prior layout is saved locally. **Restore device layout** reverses this change.
3. Choose that virtual device in the source app’s output settings. Select 7.1 speaker output, then restart its playback/audio engine if necessary. **Use system-wide** changes the Mac default output to the virtual device. All apps then need a linked route to become audible. **Restore default output** returns the system default to the selected physical output. If Arcveil changed the system output, pausing or quitting also restores a physical output. Apps explicitly pinned to a virtual device still need their own output setting changed.
4. Choose a default playback device at the top, or use the output menu on an individual pinned app. Do not select a loopback device as the binaural destination. A DAC without software volume uses its physical knob.
5. Select Studio or Room. Watch the live channel activity under the input controls. Windows/WAV order is FL, FR, C, LFE, rear L/R, side L/R. Choose Side surrounds first only when the source uses that order.

For Recall, disable its headphone-surround renderer and the game’s headphone/Atmos renderer when supplying discrete speakers to Arcveil. Recall’s Wine driver recognizes surround speaker labels. Select the virtual output and 7.1 speaker mode, then restart the game’s audio engine. If Recall already renders surround to stereo, keep Arcveil on Native with discrete input off instead. Stacking the two HRTF renderers damages cues.

## Linux

Choose **Audio input → Real 7.1** in the linked source drawer. Arcveil creates an eight-channel sink and moves the app stream to it. Configure 7.1 speakers in the source, or select the displayed Arcveil sink and restart playback if the source remains stereo. The source-reported channel count helps identify this. PulseAudio/PipeWire may remix a stereo stream into a wider sink. Such remixing does not contain independent rear information.

Hardware output rows set the default sink and its volume. Changing output rebuilds linked routes and releases the previous destination.

## Testing

`Tests/MultichannelLive.swift` sends isolated known signals to BlackHole and checks each captured input independently, nonzero output to both ears, expected left/right direction and different front/rear ear-energy ratios. It uses a quiet software test level and does not change system volume or the system default output. It requires BlackHole 16ch and a 48 kHz physical output.

```sh
bash build.sh
swiftc -O Sources/Audio.swift Sources/OutputHardware.swift Sources/Space.swift Sources/Headphone.swift Sources/Reflection.swift Sources/EarData.swift Tests/MultichannelLive.swift -o build/multichannel-live
build/multichannel-live
```

Linux `multichannel-test` checks eight-channel server routing and binaural output. The route regression can also run a rear-only eight-channel source alongside an independently controlled stereo source.

```sh
cd linux
make test multichannel-test
bash tests/session.sh ./multichannel-test
bash tests/session.sh python3 tests/routing.py ./route-test --eight
SERVER=pulse bash tests/session.sh ./multichannel-test
```

Use the isolated test server, never a shared desktop sound server, for these Linux tests. Physical IEM perception, the game’s output settings and source decoder mapping require separate verification. A successful synthetic channel test does not prove a game is currently sending 7.1.

## Player validation

A live IINA 1.4.3 check decoded a generated 7.1 PCM file into BlackHole 16ch. The per-process route captured nonzero input in all eight intended channels and produced binaural stereo. Tests restored the virtual device’s prior layout afterward. This validates the player path; no Overwatch gameplay or physical BTR7/IEM listening test was performed.

Generate a fresh long fixture to avoid an already-open player reusing a cached short file. Configure IINA for 7.1 speaker output to BlackHole 16ch, play the file, then run `Tests/IINA71.swift` using the same source list as the live routing check above. The helper waits for all eight channels with a 30-second timeout.

```sh
python3 Tests/make71.py
```

## Pins and waiting sources

Pins represent your selection, not the current health of an audio route. An idle app, a missing virtual input or an unplugged output remains pinned. When an app has not yet selected the required 7.1 input device, Arcveil waits without muting its original output. A short status explains what is missing. Arcveil retries recoverable routes and reconnects when the saved device returns. A 7.1 input still needs the source app to send audio to the virtual device; selecting headphones in Arcveil chooses the processed output and does not change the source app’s own output setting.

Core Audio may expose a default-device aggregate when it combines or routes devices. That aggregate is not another pair of headphones. Arcveil hides aggregate and virtual helpers from normal playback choices. Mono Bluetooth headset modes can play audio but cannot preserve binaural stereo cues; use a stereo output for surround.
