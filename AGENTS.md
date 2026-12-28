# AGENTS.md – Orchid

Flutter music player (shadcn_flutter). Third-party sources use the Eclipse addon protocol.

## Built-in

| Source | Role |
|--------|------|
| **iTunes Search API** | Primary search + 30s preview fallback |
| **Spotify Web API** | Playlist import only |
| **Spicy Lyrics** | Lyrics after play (syllable sync via Apple Music ID, Spotify ID or ISRC) |

These are not Eclipse addons; they do not need installing.

## External Eclipse addons

User pastes manifest URL. Used for extra search hits and full-length streams.

### Search merge
1. iTunes
2. Installed addons with `search`
3. Dedupe by ISRC or normalized title+artist (prefer stream-addon rows)

### Playback resolve
1. Stream from the result's addon if it has `stream`
2. Else match on each stream addon via its `/search`
3. Else iTunes preview URL

Requires a normal `{ "url": "…" }` stream response (not client-resolved).

## Files

```
lib/services/addon_service.dart   # iTunes + addons + resolve + debug log
lib/services/lyrics_service.dart  # Spicy Lyrics API + LRCLIB
lib/services/spotify_service.dart # Spotify playlist import
lib/services/player_service.dart  # just_audio + lyrics fetch
lib/screens/home_screen.dart      # UI
```

## Notes

- **Spicy Lyrics** returns Apple Music syllable-level sync (karaoke timing).
- Accepts an Apple Music track ID, a Spotify track ID or an ISRC.
- Zero auth, CORS-enabled — works from any Flutter client.
- Lookup method: `GET /v1/lyrics/{ID}` with Bearer token auth

### Resolution order

1. The track's own Spotify ID, Apple Music ID (`itunes` / `apple-music` sources) or ISRC
2. `GET /v1/tracks/search` on Spicy Lyrics by title, artist and length
3. LRCLIB line-level lyrics

Timing is only used when it fits the length of the audio being played.

## Spicy Lyrics Usage Examples

```dart
/// WORKING API CALL:
/// GET /v1/lyrics/{SPOTIFY_TRACK_ID} with Bearer token auth

final trackId = '7MXVkk9dbS6I95tUf04r1a';  // From Spotify URL
final url = Uri.parse('https://api.spicylyrics.org/v1/lyrics/$trackId');
final headers = {
  'Authorization': 'Bearer sl_sk_169LGcgCR0Jd02kORnaebr1XxJm59eIjb5NpDJ7zgKM',
};

/// Usage in your app:
// Requires spotifyTrackId field in TrackResult model
final lyrics = await LyricsService().fetchFor(track);

/// Response structure:
/// {
///   "Body": {
///     "plain": "...",           // Plain text lyrics
///     "sync": [...],             // Sync timestamps for karaoke
///     "source": "apple_music"    // Which provider provided the lyrics
///   },
///   "Status": 200,
///   "Type": "object"
/// }
```

API Base: `https://api.spicylyrics.org/v1/lyrics/{SPOTIFY_TRACK_ID}`  
Auth Header: `Authorization: Bearer sl_sk_169LGcgCR0Jd02kORnaebr1XxJm59eIjb5NpDJ7zgKM`

## Development Environment
- **Flutter SDK**: `/home/mia/Documents/sdk/flutter` (use this path for build/analyze commands)

## Project Architecture

The Orchid music player is built using Flutter with a modular architecture that:

1. **Core Services**:
   - `AddonService`: Manages Eclipse addons and handles search/resolve logic
   - `LyricsService`: Fetches lyrics using Spicy Lyrics API
   - `SpotifyService`: Imports public Spotify playlists
   - `PlayerService`: Manages audio playback with just_audio

2. **UI Components**:
   - `HomeScreen`: Main interface for searching and playing music
   - `ShellScreen`: Navigation between search and settings screens
   - Various widgets for player controls, lyrics display, and UI elements

3. **Eclipse Addon Protocol**:
   - Supports both `search` and `stream` capabilities in addons
   - Implements a multi-layered resolution strategy
   - Provides fallback mechanisms for when primary sources fail

The project follows a clean architecture pattern with clear separation of concerns between UI, business logic, and data access layers.