# Orchid 1.0

Orchid is a Flutter music player for discovering music, building a personal library and playing audio from Eclipse-compatible add-ons.

## Getting started

1. Sign in with a Petal account. Open **Settings → Sources** and add a compatible source using its base URL or manifest URL.
2. Search the catalog for music. Full playback depends on your sources. Some results only have a preview.
3. Use a song’s menu to save it, mark it as a favorite, add it to a playlist, play it next or append it to the queue.
4. Choose **Your Library** in Search to find saved music, favorites, playlists and downloads without searching the online catalog.

### Playback and playlists

Drag upcoming songs to change the order, remove individual entries or clear upcoming music. **Keep Playing** controls recommendations after your queue ends. Orchid also supports radio, synced lyrics when available, equalization, normalization and crossfade.

Open a playlist to edit its name, add saved songs, remove songs or change the order. Starting a song in a playlist keeps that playlist in the queue.

### Offline listening

Choose **Download** in the song menu for music you have permission to save. Keep Orchid open while the transfer completes. Open **Library → Downloaded** to search, play or remove device copies. Downloads are local to the account and device. Removing a download leaves the library entry intact.

Direct audio files up to 512 MiB are supported. Previews, segmented playlists and protected streams are unsupported. The source and device decoder determine playback compatibility. Downloads use device storage until removed. If a previously verified, saved session cannot reach Petal at launch, Orchid offers a downloads-only view. Signing out or receiving a rejected session requires signing in again.

### Linux x64

Extract the archive from [Releases](https://github.com/kawaiiepic/Orchid/releases) and run `./orchid` inside the extracted directory. Keep the `lib` and `data` directories beside the executable. Use a recent glibc distribution with GTK 3, libmpv.so.2, SQLite and a working desktop audio service. Verify the archive with `sha256sum -c orchid-1.0.0-linux-x64.tar.gz.sha256` from the directory containing both downloads.

### Connections

See [Orchid Connect](docs/orchid-connect.md) for device controls. On Linux and macOS, enable **Settings → Connections → Discord Rich Presence** to share the current song and artist during playback. This is off by default and requires the Discord desktop client with activity sharing enabled.

## Development

Use Flutter stable with Dart 3.6 or newer, the platform build tools and Rust for the native audio engine. The iOS workflow pins Flutter 3.47.9. Platform projects are checked in.

```sh
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
flutter run
```

On a machine with an audio output, run `flutter test --dart-define=ORCHID_NATIVE_AUDIO_TEST=true` to include native playback tests. Run `scripts/package_linux.sh` on Linux x64 from a clean checkout to generate a release archive and checksum under `build/releases`. See [TestFlight setup](docs/testflight.md) for iOS signing and distribution.

## Eclipse sources

| Endpoint | Expected response |
|---|---|
| `GET /manifest.json` | Source ID, name and supported resources |
| `GET /search?q=…` | An object containing a `tracks` array |
| `GET /stream/{id}` | An object containing a playable `url` |

Only install sources you trust. A source handles search and playback requests and determines which music is available.

## TestFlight features

Mix Builder combines up to three artists or genres into a playable queue of up to 25 songs. Preview the list and save it to Playlists. Offline plays are queued separately for each account (up to 500 listens). Replay accepts plays from the past seven days and groups them by sync date in UTC.

- **Playlists → Shared playlists** lets you create a collection or join one with an invitation code. You can also create a shared copy of a personal playlist. Members can rename it and change the track list. The owner can generate a new seven-day code to invalidate the previous code or delete the playlist for everyone. Changes refresh every 15 seconds while the page is visible. If another member saves first, review the latest version before editing again. Only song metadata is shared. Each member needs their own playback sources.
- **Home → Picked for You** ranks music using recent listens, favorites, followed artists and mixes. Hide a suggestion to tune future picks on the same device, or undo the hide.
- **Audio Pipeline → Spatial stereo** offers headphone crossfeed and a wider stereo image. Both modes process stereo locally. The default is Off. This does not provide Dolby Atmos decoding or head tracking.
