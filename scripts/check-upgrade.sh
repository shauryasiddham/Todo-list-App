#!/usr/bin/env bash
# Proves that tasks made in earlier versions of Tidal open intact in this build. Build machines only:
# it works on the real Tidal folder, so it refuses to run anywhere that isn't CI.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "${CI:-}" == "true" ]] || { echo "Only runs on CI."; exit 1; }

DATA="$HOME/Library/Application Support/Tidal"
for FROM in 2.2.0 3.0.0 3.1.0; do
echo "== from $FROM"
OLD="$(mktemp -d)"
curl -fsSL -o "$OLD/Tidal.zip" "https://github.com/shauryasiddham/Todo-list-App/releases/download/v$FROM/Tidal.zip"
ditto -x -k "$OLD/Tidal.zip" "$OLD"
# This is the build machine's own folder, holding only what this script put there.
rm -rf "$DATA"
mkdir -p "$DATA/Import"
cat > "$DATA/Import/a.json" <<'JSON'
{"version":1,"tasks":[
 {"id":"1","text":"Maths worksheet dec 5 2030 #School p2","notes":"From Mr Tan"},
 {"id":"2","text":"Call Grandma every sun 6pm #Personal /Family p1"},
 {"id":"3","text":"Plan the trip"}]}
JSON
"$OLD/Tidal.app/Contents/MacOS/Tidal" & PID=$!
for _ in $(seq 40); do [[ -e "$DATA/Import/a.json" ]] || break; sleep 1; done
sleep 4
kill "$PID" || true
wait "$PID" 2>/dev/null || true
# As if the section had been closed in the old version.
sqlite3 "$DATA/Tidal2.store" "UPDATE ZTASKSECTION SET ZISCOLLAPSED = 1 WHERE ZNAME = 'Family'; SELECT changes();" | grep -qx 1

ls -la "$DATA"
if ! build/Tidal.app/Contents/MacOS/Tidal --check-store > "$OLD/out.txt" 2> "$OLD/err.txt"; then
  echo "error: the new version could not read the old database"
  cat "$OLD/out.txt" "$OLD/err.txt"
  sleep 8
  for report in "$HOME/Library/Logs/DiagnosticReports"/Tidal*.ips; do
    [[ -e "$report" ]] && python3 - "$report" <<'PY'
import json, sys
body = json.loads(open(sys.argv[1]).read().split("\n", 1)[1])
print("error: crash", body.get("exception"), body.get("asi"))
images = body["usedImages"]
for f in body["threads"][body["faultingThread"]]["frames"][:25]:
    print("error: frame", images[f["imageIndex"]].get("name"), f.get("symbol"), f.get("sourceLine", ""))
PY
  done
  exit 1
fi
OUT="$(cat "$OLD/out.txt")"
echo "$OUT"
grep -q "^tasks: 3$" <<<"$OUT"
grep -q "^Maths worksheet | School | p2 | 2030-12-0[45]T.* | false | - | From Mr Tan | automatic$" <<<"$OUT"
grep -q "^Call Grandma | Personal | p1 | .* | true | every sun |  | automatic$" <<<"$OUT"
grep -q "^Plan the trip | Inbox | p4 | - | false | - |  | automatic$" <<<"$OUT"
grep -q "^section: Family | Personal | closed$" <<<"$OUT"
echo "✓ A $FROM database opens with every task intact"
done
