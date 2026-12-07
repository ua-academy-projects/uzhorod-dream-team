#!/bin/sh
set -eu

host=$1
src=$2
dest=$3
limit=65536
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
cp -a "$src/." "$t/"
cd "$t"

for d in live/* archive/*; do
  [ -e "$d" ] || continue
  [ "$(basename "$d")" = "$host" ] || rm -rf "$d"
done
for f in renewal/*.conf; do
  [ -e "$f" ] || continue
  [ "$f" = "renewal/$host.conf" ] || rm -f "$f"
done
if [ -d "archive/$host" ]; then
  for f in "archive/$host"/*; do
    keep=0
    for l in "live/$host"/*.pem; do
      [ "$(readlink -f "$l")" = "$(readlink -f "$f")" ] && keep=1
    done
    [ "$keep" = 1 ] || rm -f "$f"
  done
fi
find . | while read -r p; do touch -h -r "$src/$p" "$p"; done

umask 077
tar cf - . | gzip -n | base64 -w0 > "$dest.tmp"
size=$(wc -c < "$dest.tmp")
if [ "$size" -gt "$limit" ]; then
  rm -f "$dest.tmp"
  echo "warning: Let's Encrypt state is $size bytes, over the $((limit / 1024)) KiB secret limit; not saved" >&2
  exit 0
fi
mv "$dest.tmp" "$dest"
