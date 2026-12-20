#!/bin/bash
# Double-click to play in your own browser (needs internet for the 3D library). Close this window to stop.
cd "$(dirname "$0")" || exit 1
PORT=8794
( sleep 1; open "http://localhost:$PORT/" ) &
echo "Young tyrant is running at http://localhost:$PORT/"
echo "Close this window when you are done playing."
# "no-store" makes the browser load the newest version of the game every time
exec python3 -c '
import sys
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
class H(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store"); super().end_headers()
    def log_message(self, *a): pass
ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
' "$PORT"
