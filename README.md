# Riff

A small open-source iPhone music player that streams audio from YouTube Music. Nothing is downloaded or stored on the phone except your library (album, playlist and liked-song lists).

**Features:** search songs and albums · save albums to your library · create, rename and reorder playlists · liked songs · play queue with Play Next / Add to Queue · background playback · lock screen and Control Center controls.

**Audio quality:** Riff plays the highest-bitrate audio-only stream iOS can play natively (AAC/M4A, usually ~128 kbps). YouTube's Opus streams come in WebM, which iOS's built-in player can't play.

> Streaming YouTube outside YouTube's own player is against YouTube's Terms of Service. Use at your own risk. YouTube changes things often, so search or playback can break until the YouTubeKit dependency or `Sources/InnerTube.swift` is updated.

---

## 1. Build the app on GitHub (no Mac needed)

1. Create a free account at github.com, then create a new **public** repository (macOS build minutes are free for public repos).
2. Upload this whole folder to the repo, **including the hidden `.github` folder**. (Drag the folder contents into "uploading an existing file", or use GitHub Desktop.)
3. Open the repo's **Actions** tab. The **Build IPA** workflow runs automatically on every push to `main` (or click **Run workflow**).
4. When it finishes (~5–10 min), open the run and download the **Riff-ipa** artifact. Unzip it to get `Riff.ipa`.

If the build fails, copy the error lines from the log and fix them (or paste them to Claude).

## 2. Install on your iPhone from Windows

1. Install **iTunes** and **iCloud** from Apple's website (the direct-download versions, *not* the Microsoft Store versions). Sideloadly needs them.
2. Install **Sideloadly** from sideloadly.io.
3. Plug your iPhone into the PC with a cable, unlock it and tap **Trust**.
4. Open Sideloadly, drag in `Riff.ipa`, enter your Apple ID and click **Start**.
5. On the iPhone:
   - **Settings → Privacy & Security → Developer Mode** → turn on and restart (iOS 16+).
   - **Settings → General → VPN & Device Management** → trust your Apple ID.
6. Open Riff.

**7-day limit:** apps signed with a free Apple ID stop opening after 7 days. Re-run Sideloadly with the same IPA to refresh (your library is kept). Sideloadly can also auto-refresh over Wi-Fi while your PC is on. A paid Apple Developer account ($99/yr) extends this to a year.

## Project layout

```
project.yml               XcodeGen spec (generates the Xcode project in CI)
.github/workflows/        GitHub Actions build that produces Riff.ipa
Sources/
  InnerTube.swift         YouTube Music search + album pages
  Player.swift            Streaming (YouTubeKit -> AVPlayer), queue, lock screen
  Library.swift           Albums, playlists, liked songs (saved as JSON)
  Views/                  SwiftUI screens
```
