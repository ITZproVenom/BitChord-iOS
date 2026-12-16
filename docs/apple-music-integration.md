# Apple Music experimental integration

Open Settings → Apple Music to authorize, search the official catalog, browse the first 100 library songs, and play through SystemMusicPlayer. No Apple ID passwords, developer tokens or subscription credentials are stored by BitChord.

Before testing catalog requests, the signing team's matching explicit App ID must have the MusicKit App Service enabled in Apple's developer portal. A generic third-party signing certificate may not satisfy that requirement. Configure Lossless Audio under iOS Music settings. The system player handles protected playback; no codec or bitrate is measured or asserted.

This is a separate player and queue. Apple Music tracks are not yet reported by BitChord's existing Discord observer and cannot use its stream downloads, DSP or automix. Existing native playback is paused when starting Apple Music. Switching back to BitChord playback should be tested for interruption behavior.

Test: fresh launch before granting access; denied and granted permission; library and search; subscription playback, transport and background; native BitChord playback and existing Discord RPC regressions. Verify lossless on a supported physical audio route. The PR workflow produces an unsigned IPA, not a signed or device-tested release.

## Temporary build dependency workaround

The experimental unsigned IPA workflow sets `BITCHORD_DSP_ONLY=1` because Microsoft's ONNX Swift repository returns 404. This excludes the unavailable dependency and uses the existing DSP fallback in AutomixModelSession. Neural beat/downbeat and vocal inference are not available in this variant. Full builds and the normal test workflow still require the original ONNX dependency; no tests are falsely marked as passing. No replacement binary is downloaded.
