# Copies the game into a scratch folder with the fake-controller test helpers (t.js) added. Usage: bash sync.sh <scratch folder>
S="$(cd "$(dirname "$0")/../.." && pwd)"; D="$1"; mkdir -p "$D/js"
cp "$S/index.html" "$D/index.html"; rm -f "$D"/js/*.js; cp "$S"/js/*.js "$D/js/"; cp "$S/tools/test-helpers/t.js" "$D/t.js"
python3 - "$D/index.html" <<'P'
import sys;p=sys.argv[1];s=open(p).read();s=s.replace('<script src="js/world.js">','<script src="t.js"></script>\n<script src="js/world.js">',1);open(p,'w').write(s)
P
echo synced
