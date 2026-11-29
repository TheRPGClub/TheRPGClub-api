#!/usr/bin/env bash
# Refreshes db/seeds/development/games.json from prod GameDB (read-only).
# snapshot_games.rb is not in the deployed image, so it is passed inline.
#
#   script/dev_seed/snapshot.sh            # first started machine
#   script/dev_seed/snapshot.sh <machine>  # a specific one
set -euo pipefail
cd "$(dirname "$0")/../.."

app=therpgclub-api
machine=${1:-$(fly machines list -a "$app" --json | ruby -rjson -e 'puts JSON.parse($stdin.read).find { |m| m["state"] == "started" }.fetch("id")')}
script=$(base64 -w0 script/dev_seed/snapshot_games.rb)
out=$(mktemp)
trap 'rm -f "$out"' EXIT

fly machine exec "$machine" -a "$app" --timeout 240 \
  "/rails/bin/rails runner 'require \"base64\"; eval(Base64.decode64(\"$script\"))'" > "$out"

sed -n '/---SNAPSHOT-BEGIN---/,/---SNAPSHOT-END---/p' "$out" | sed '1d;$d' | tr -d '\r\n' | base64 -d |
  ruby -rzlib -rjson -e '
    data = JSON.parse(Zlib::Inflate.inflate($stdin.read))
    File.write("db/seeds/development/games.json", JSON.pretty_generate(data) + "\n")
    puts "Wrote #{data.fetch("games").size} games (taken #{data.fetch("taken_at")})"
  '
