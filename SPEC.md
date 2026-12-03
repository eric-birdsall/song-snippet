# Song Snippet — design spec

A Heardle-style "name that song" party game for one Mac, driven by your Spotify Premium account.

## Platform
- Local web page at `http://127.0.0.1:8765` (Spotify rejects `localhost` redirect URIs; loopback IP is allowed).
- Mac app (`tools/SongSnippetApp.swift`): built-in loopback server plus a WKWebView window. Links and
  the Spotify login open in the default browser; the server spots the login redirect arriving from the
  browser (no app user-agent marker), shows a "logged in" page there, and loads `/?code=…` in the app
  window, which finishes PKCE as usual.
- Also runs from `Song Snippet.command` (Python static server + browser) or GitHub Pages.
- Single HTML/JS app, no build step. Big dark UI that reads well on a TV.

## Spotify
- One free Spotify developer app (Development Mode). Only the owner's account logs in, so the
  5-user allowlist cap (2026 rules) doesn't matter. Owner must keep Premium.
- Auth: Authorization Code + PKCE (no client secret). Token + refresh token in `localStorage`.
- Scopes: `user-read-playback-state user-modify-playback-state user-library-read
  playlist-read-private playlist-read-collaborative user-top-read`.
- Playback: Web API Connect endpoints on the Mac's Spotify app. Start track at 0:00; start the
  clip timer only once playback state reports the track is playing (absorbs Connect latency);
  pause at clip end. If no Spotify device is active, prompt to open Spotify.
- Unavailable to new apps: recommendations, audio features, Spotify editorial/algorithmic playlists.

## Song pool (chosen at game setup, sources can be combined)
- Your playlists: owned or collaborative only (Feb 2026 API change: other people's playlists
  return metadata but no tracks; `GET /playlists/{id}/items`, track under `item`)
- Liked Songs
- Top tracks (short / medium / long term)
- Artist catalog (search artist → `/artists/{id}/albums` (albums + singles, up to 40) →
  `/albums/{id}/tracks`; artist top-tracks endpoint was removed in Feb 2026)
- Filters: skip tracks < 30 s; optional "no explicit"; optional "no kids' songs" (known kids' artists,
  kid words in artist/album names, artist genres via `/artists/{id}`, cached in `localStorage`);
  hidden artists (added from the reveal screen); avoid songs played in recent games
  (history in `localStorage`).

## Guessing
- Autocomplete from the whole Spotify catalog (`/search`, limit 10 = the 2026 max, ~250 ms debounce).
- A guess is correct when normalized title + primary artist match (strip "- Remastered…",
  "(feat. …)", "(Live…)", punctuation, case), so any release of the same song counts.

## Clip stages (both modes)
1 s → 2 s → 4 s → 7 s → 11 s → 16 s. Current clip can be replayed freely.

## Classic mode (endless)
- 6 tries per song; Skip or wrong guess advances to the next stage.
- Song after song from the chosen pool; track streak and average stage solved.
- Reveal: album art, title, artist; song keeps playing.

## Competitive mode (turn-based)
- 2–4 teams (default 2), 10 songs (adjustable).
- Each stage belongs to the next team in rotation; on your turn: replay, Guess, or Pass.
- Points by stage (1/2/4/7/11/16 s): 10 / 9 / 6 / 4 / 2 / 1, i.e. round(10 × 0.1^((t−1)/15)). Wrong guess = pass, no penalty.
- Song ends when someone is right or after stage 6 (no "last call").
- Starting team rotates each song so everyone gets the hard 1 s clip equally.
- Final scoreboard after the last song.

## Setup docs
README with ~5 steps: create Spotify developer app, add redirect URI
`http://127.0.0.1:8765/`, double-click launcher, paste Client ID into the setup screen
(saved in `localStorage`, no config file), log in.
