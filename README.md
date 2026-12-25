# Nova — Expo migration starter

This repository is being migrated from the original SwiftUI app to Expo / React Native.

## Current status

This is the first runnable migration scaffold, not a completed feature-for-feature port.

Implemented in this pass:
- Expo SDK 58 project setup.
- Existing `ytmusic.ts`, `audioplayer.ts`, `polyfills.ts`, `ytCache.ts`, and `lyrics.ts` retained.
- YouTube Music search screen.
- YouTube Music stream resolution and Expo Audio playlist playback wired into the app.
- Background audio and lock-screen metadata configuration.
- Original SwiftUI app retained at `legacy/App.swift` as the source of truth for features still to migrate.
- GitHub Actions workflow builds an unsigned iOS IPA for import into LiveContainer.

Still to port from the original Swift app:
- Saved library, likes, playlists and JSON persistence.
- Local audio file import and metadata reading.
- Audius browsing and streaming.
- Background image/video picker and playback.
- Full player screen, queue management and settings.
- Lyrics screen integration and the original audio-effects / sleep-timer UI.

## Build

The GitHub Actions workflow runs on pushes to `main` or `master`, or manually.

It installs Expo dependencies, checks the iOS bundle, generates the native iOS project, builds `Nova.app` without Apple distribution signing, then packages it as `Nova.ipa`.

Download the `Nova-unsigned-IPA-for-LiveContainer` artifact from the workflow run and import it in LiveContainer.

LiveContainer's JIT-less mode must already be configured with the certificate imported from SideStore. LiveContainer signs guest apps on-device in that mode.

## First-time setup / notes

1. Commit and push the contents of this project to the GitHub repository.
2. Open Actions and run **Build Nova IPA**.
3. If the build fails, send the complete failed step log before changing package versions.
4. Import the resulting IPA in LiveContainer.

The `expo.extra.eas.projectId` value is a placeholder and is not needed by the current GitHub Actions Xcode build. It can be replaced when/if the project moves to Expo's hosted build service.

## Important technical note

`ytmusic.ts` uses `new Function()` for YouTube player signature deciphering. That path must be tested on the actual iPhone / Hermes runtime. A successful IPA build does not prove that YouTube playback will work at runtime.
