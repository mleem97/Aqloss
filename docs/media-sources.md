# Remote media sources (Jellyfin, Plex, Emby, Subsonic, ...)

Goal: use Aqloss as the client for self-hosted music, podcast and audiobook
servers, with the same comfort as Spotify, and keep it a **separate plugin**
that the user installs.

## Status

- Core: HTTP(S) streaming in the Rust decoder (`rust/src/http_source.rs`,
  range requests with seek). This is the foundation every source needs.
- Plugin system: `.aqx` plugins are Lua/webhook only today. They can call
  HTTP and read their own folder, but cannot add UI, tracks or audio sources.

## Protocol families

Most servers speak one of four APIs. One adapter per family covers many
products; a few servers need a dedicated adapter.

| Family | Servers | Clients that define the behaviour |
| --- | --- | --- |
| OpenSubsonic / Subsonic | Navidrome, Airsonic, Gonic, Ampache, Funkwhale, Astiga, Koel, Booksonic | Symfonium, Feishin, Amperfy, DSub, Ultrasonic, play:Sub |
| Jellyfin | Jellyfin (Emby is close) | Finamp, Jellify, Manet Music, Symfonium (Jellyfin mode) |
| Plex | Plex Media Server | Plexamp, Symfonium, Feishin |
| Audiobookshelf | Audiobookshelf (audiobooks, podcasts) | Audiobookshelf app |
| Podcast | any RSS feed, gPodder API, Podcast Index | AntennaPod, gPodder |

Other source types worth an adapter later: WebDAV, UPnP/DLNA, MPD, SFTP/SMB
mounted folders (already covered by the local library).

## Common capabilities to model

- Instances: several servers at once, each with its own credentials.
- Browse tree: library / artist / album / playlist / podcast / audiobook.
- Track item: id, title, artist, album, duration, track number, cover URL,
  stream URL, download URL, size, bitrate, suffix.
- Play state: scrobble, favorite/loved, resume position, bookmarks.
- Podcasts and audiobooks: channels, seasons, chapters, playback speed.

## Offline mode

- Pin a track, album or playlist ("download").
- Download manager: queue, resume, retry, checksum, per-instance quota,
  global size cap with LRU eviction of unpinned items.
- A manifest per instance maps remote ids to cached files and their
  validators (etag / last-modified).
- Periodic refresh updates pinned items, removes deleted ones and keeps
  the cache current while online.
- Offline browsing shows pinned media and marks the rest as unavailable.

## Availability

- Per-instance health checks (ping endpoint, auth probe) with backoff.
- States: online, offline (network), unauthorized (credentials), degraded.
- Media of an offline instance is hidden from browse/search, except
  downloaded items which keep working.
- The instance overview shows "N media unavailable" and clears it
  automatically once the instance answers again.

## Plugin boundary

To stay a separate, user-installed plugin, Aqloss needs a source plugin
contract in addition to the Lua event API:

1. A manifest declares the source type, config fields (server URL, auth
   method) and capabilities (stream, download, podcasts, audiobooks).
2. The plugin implements a small set of calls: `init(config)`,
   `browse(parentId)`, `streamUrl(itemId)`, `downloadUrl(itemId)`,
   `coverUrl(itemId)`, `scrobble(itemId)`, `ping()`.
3. Aqloss renders a generic browser and instance manager from the manifest,
   so plugins need no custom UI code.
4. Lua plugins can implement the calls with `http_get`/`http_post` and
   `json_decode`; heavier sources can ship a helper binary that speaks the
   same local contract.

## Phases

1. HTTP streaming in the engine (done) and remote tracks in the player.
2. Source plugin contract + generic instance/browser UI.
3. Adapters: OpenSubsonic, Jellyfin, Plex, Audiobookshelf, podcast RSS.
4. Offline mode with cache refresh and eviction.
5. Availability states in the instance overview.
