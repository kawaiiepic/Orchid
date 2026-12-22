# Orchid 1.0.0

## Listening

- Save supported direct audio files from the song menu. Search or play them in **Library → Downloaded**, including when a previously verified session cannot connect at startup.
- Choose **Play Next** on desktop or mobile. Drag upcoming songs into order, remove individual tracks or clear the remaining queue with confirmation.
- Repeat All wraps to the start. Selecting a repeated song respects its position. Removing an upcoming track also clears its prepared audio.

## Library

- Switch between **Catalog** and **Your Library**. Local search includes songs, artists, albums, playlists, favorites and downloads. Each search mode has its own recent searches.
- Rename a playlist, add saved songs, remove tracks and drag them into order before saving. Deletion asks for confirmation.
- Playing from a playlist or Favorites keeps the collection in its saved order when shuffle is off.

## Distribution

The attached build targets Linux x64 with GTK 3, libmpv.so.2 and a recent glibc. Extract the archive and launch the bundled `orchid` executable. See the README for setup and checksum verification.

Orchid requires a Petal account for initial setup. Full tracks depend on your configured sources. Download only music you have permission to save. Downloads are device-local, limited to 512 MiB per file, and exclude previews and segmented streams.
