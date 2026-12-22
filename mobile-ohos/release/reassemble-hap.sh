#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
base='ai-elf-0.2.1-ohos-signed-interconnect-control-r7.hap'
expected='2864036c64263a629301ff8899b74bb1f5fbb34077ad5495ad40ebea07ce1727'
out="$base"
tmp="$out.reassembling"
: > "$tmp"
for part in "$base".part*; do
  cat -- "$part" >> "$tmp"
done
mv -f "$tmp" "$out"
actual=$(sha256sum "$out" | awk '{print $1}')
if [ "$actual" != "$expected" ]; then
  echo "SHA256 mismatch: $actual" >&2
  exit 1
fi
echo "Reassembled OK: $PWD/$out"
echo "SHA256: $actual"
