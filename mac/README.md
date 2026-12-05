# JeffStudio for macOS

Native Swift/SwiftUI version of JeffStudio. Built by GitHub Actions (`.github/workflows/mac.yml`, a copy is in `mac-build.yml`)
on a macOS runner; the universal `JeffStudio.dmg` is attached to the `mac-v3.11` release.

Build locally on a Mac: `bash mac/build-app.sh` → `mac/dist/JeffStudio.dmg`.

| Feature | macOS implementation |
|---|---|
| Voice changer | AVAudioEngine: TimePitch, Apple Distortion AU (ring mod / bit crush / drive / comb), 5-band EQ, Delay, Reverb |
| Reactions | Synthesized sounds + your own files, AVAudioPlayerNode, global hotkeys |
| Virtual mic | Output to BlackHole 2ch; a second engine plays voice/reactions to your speakers |
| Mixer | Core Audio process taps + private aggregate devices (macOS 14.4+) |
| Mic cleanup | Apple voice processing (noise/echo), EQ, AUDynamicsProcessor gate + compressor |
| Capture | ScreenCaptureKit → AVAssetWriter (H.264/AAC), 5-second-segment replay buffer, SCScreenshotManager |
| Hotkeys | Carbon `RegisterEventHotKey` (no Accessibility permission) |

The app is ad-hoc signed only. Users must allow it once — see `README-Mac.txt`.
