# Song Snippet

A "name that song" party game for one Mac. It plays short clips from your Spotify library through the Spotify app, and the clips get longer until someone names the song.

- **Classic:** endless songs, 6 tries each, with clips of 1 / 2 / 4 / 7 / 11 / 16 s.
- **Competitive:** 2–4 teams take turns, one stage each. A song is worth 10 points at 1 s, falling exponentially to 1 point at 16 s (10 / 9 / 6 / 4 / 2 / 1).

You need **Spotify Premium** and the **Spotify app** installed on the Mac.

**Play online:** <https://eric-birdsall.github.io/song-snippet/>. The setup screen walks each player through connecting their own Spotify. To get a Dock icon, use **Install** in Chrome (or File → Add to Dock in Safari).

## Mac app download

**Download:** <https://github.com/eric-birdsall/song-snippet/releases/latest>. Get the `.dmg`, open it, and drag **Song Snippet** into **Applications**. It runs on Apple silicon and Intel Macs (macOS 12 or later) and needs nothing else installed.

The app isn't signed with an Apple Developer ID, so the first time you open it macOS says it can't verify it. Click **Done**, then go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to the Song Snippet message. You only do this once.

Then follow the Spotify setup below, starting at step 1. The game runs in its own window and is served from `http://127.0.0.1:8765/`, so that is the redirect URI to use. When you click **Log in with Spotify**, the login page opens in your normal browser (so Google and Apple sign-in work). Once you're in, the browser says so and the app logs in by itself.

## One-time setup (about 5 minutes)

1. Go to <https://developer.spotify.com/dashboard>, log in, and click **Create app**.
   - Name and description: anything (for example "Song Snippet").
   - **Redirect URI:** `http://127.0.0.1:8765/`. Type it exactly, including the trailing slash.
   - **APIs used:** tick **Web API**.
   - Save.
2. Open the app's **Settings** and copy the **Client ID**. You don't need the Client Secret.
3. Double-click **`Song Snippet.command`**. If macOS blocks it, right-click it, choose **Open**, then click **Open** again.
4. Paste the Client ID into the page, then click **Log in with Spotify**.
5. Open the Spotify app on this Mac.

From then on, just double-click `Song Snippet.command`. You stay logged in.

## Dock app

**Song Snippet.app** (in /Applications and on the Dock) is the easy way to play. The game opens in its own window. Use **View → Enter Full Screen** (⌃⌘F) for the TV, and Quit (⌘Q) or close the window when you're done. **View → Open in Browser** opens the same game in your browser instead.

The app keeps its own login, separate from your browser, so the first time you open it you paste the Client ID and log in once.

The app carries its own copy of the game and serves it with a small built-in web server, so it doesn't need Python. After you edit the game, run `tools/build_app.sh` to rebuild and reinstall it.

To publish a new download, run `tools/build_app.sh --release 1.1` (pick the next version). It builds `dist/Song-Snippet-1.1.dmg` without touching /Applications. Then attach the file to a GitHub release:

```bash
gh release create v1.1 dist/Song-Snippet-1.1.dmg --title "Song Snippet 1.1"
```

## Tips

- **No spoilers:** the Spotify app shows what's playing. Hide it (⌘H), and only show the game window on the TV.
- **Keyboard:** **Space** plays the current clip.
- **Playlists:** Spotify only lets apps read songs from playlists **you own or collaborate on**. To use a friend's playlist, open it in Spotify and choose *Add to other playlist → New playlist* to make your own copy.
- **Spotify's own playlists** (Today's Top Hits and similar) are blocked for apps like this one.
- **Explicit songs:** turn on "No explicit songs" on the home screen if kids are around.
- **Kids' songs:** turn on "No kids' songs" to skip children's music (handy if your kids share your Spotify). It catches well-known kids' artists, albums with names like "Nursery Rhymes" or "Songs for Toddlers", and artists Spotify files under children's genres. If one slips through, tap **Never play …** on the reveal screen. Hidden artists are listed on the home screen; tap one to bring it back.

## Files

- `index.html` is the whole game.
- `Song Snippet.command` starts a small local web server on port 8765 and opens the game.
- `SPEC.md` is the design.
