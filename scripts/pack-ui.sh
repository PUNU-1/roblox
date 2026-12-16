#!/bin/sh
# Import the original sheet as one RGBA8 game texture. Rojo maps .txt to StringValue.
set -eu
cd "$(dirname "$0")/.."
temp=$(mktemp -d)
trap 'rm -f "$temp/texture" "$temp/data.zst" "$temp/data"; rmdir "$temp"' EXIT
magick assets/ui/Tickets.png -resize 460x460! -depth 8 "RGBA:$temp/texture"
test "$(wc -c < "$temp/texture")" -eq 846400
zstd -q -19 "$temp/texture" -o "$temp/data.zst"
base64 < "$temp/data.zst" | tr -d '\r\n' > "$temp/data"
test "$(wc -c < "$temp/data")" -le 540000
test "$(wc -c < "$temp/data")" -gt 360000
split -b 180000 -d -a 1 --additional-suffix=.txt "$temp/data" src/client/UI/TicketPixels
