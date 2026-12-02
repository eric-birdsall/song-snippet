#!/bin/bash
# Double-click to start Song Snippet. Close this window to stop the server.
cd "$(dirname "$0")"
PORT=8765
URL="http://127.0.0.1:$PORT/"
if lsof -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; then
  echo "Song Snippet is already running."
  open "$URL"
  exit 0
fi
python3 -m http.server $PORT --bind 127.0.0.1 >/dev/null 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT
sleep 0.8
open "$URL"
echo "Song Snippet is running at $URL"
echo "Close this window (or press Ctrl+C) to stop it."
wait $SERVER
