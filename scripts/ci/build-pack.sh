#!/usr/bin/env bash
# Build every tool of cybersecurity-tools from source and create pack.tar.gz.
#
#   H#            source-code/<tool>/src/main.h#   -> bit build --release
#   HackerScript  source-code/<tool>/cmd/main.hcs  -> hackerc -> cargo (static musl)
#   Hacker Lang   source-code/<tool>/main.hl       -> shipped as <tool>.hl (run by `hl`)
#   wrapper       wrapper/cybersec.h#              -> bit build (links docs/ + the bit.io tui library)
#   docs          docs/                            -> library, linked into cybersec (not a separate file)
#
# Needs on PATH: h# (hsharp), bit, hackerc, cargo, g++.  Needs ./libs (HackerScript std libs).
# Env: DIST (default ./dist)  RUST_TARGET (default x86_64-unknown-linux-musl)  ONLY="tool1 tool2"
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DIST="${DIST:-$ROOT/dist}"
RUST_TARGET="${RUST_TARGET:-x86_64-unknown-linux-musl}"
ONLY="${ONLY:-}"
WORK="${WORK:-$ROOT/cache/hs-crates}"
FAILED=()
BUILT=()

say()  { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mFAIL\033[0m %s\n' "$*" >&2; FAILED+=("$1"); }
manifest_val() { sed -n "s/^-> $2 *=> *//p" "$1/Bit.hk" | head -1 | tr -d '\r'; }
wanted() { [ -z "$ONLY" ] || [[ " $ONLY " == *" $1 "* ]]; }

for c in bit hackerc cargo; do command -v "$c" >/dev/null || { echo "missing: $c" >&2; exit 2; }; done
command -v 'h#' >/dev/null || { echo "missing: h#" >&2; exit 2; }
[ -d "$ROOT/libs" ] || { echo "missing ./libs (copy HackerScript/libs here)" >&2; exit 2; }

rm -rf "$DIST"; mkdir -p "$DIST" "$WORK"
cd "$ROOT"

for dir in source-code/*/; do
  dir="${dir%/}"; [ -f "$dir/Bit.hk" ] || continue
  name="$(manifest_val "$dir" name)"; lang="$(manifest_val "$dir" lang | tr 'A-Z' 'a-z')"
  wanted "$name" || continue
  if grep -q '^\[lib\]' "$dir/Bit.hk" && [ ! -f "$dir/src/main.h#" ]; then
    say "$name: library, linked into cybersec — skipped"; continue
  fi
  say "$name ($lang)"
  case "$lang" in
    h#)
      if (cd "$dir" && bit build --release >/tmp/bit-$name.log 2>&1); then
        bin="$ROOT/cache/build/$name/release/$name"
        if [ -x "$bin" ]; then cp "$bin" "$DIST/$name"; BUILT+=("$name"); else fail "$name (binary not found)"; fi
      else tail -25 "/tmp/bit-$name.log" >&2; fail "$name"; fi ;;
    hackerscript)
      crate="$WORK/$name"; rm -rf "$crate"
      if hackerc build "$dir/cmd/main.hcs" -o "$crate" --crate-name "$name" >/tmp/hkc-$name.log 2>&1 \
         && cargo build --release --target "$RUST_TARGET" --manifest-path "$crate/Cargo.toml" >>/tmp/hkc-$name.log 2>&1; then
        cp "$crate/target/$RUST_TARGET/release/$name" "$DIST/$name"; BUILT+=("$name")
      else tail -25 "/tmp/hkc-$name.log" >&2; fail "$name"; fi ;;
    *)
      if [ -f "$dir/main.hl" ]; then cp "$dir/main.hl" "$DIST/$name.hl"; chmod 755 "$DIST/$name.hl"; BUILT+=("$name.hl")
      else fail "$name (unknown language '$lang')"; fi ;;
  esac
done

# Hacker Lang tools have no Bit.hk
for dir in source-code/*/; do
  dir="${dir%/}"; name="$(basename "$dir")"
  if [ ! -f "$dir/Bit.hk" ] && [ -f "$dir/main.hl" ] && wanted "$name"; then
    say "$name (hacker lang)"; cp "$dir/main.hl" "$DIST/$name.hl"; chmod 755 "$DIST/$name.hl"; BUILT+=("$name.hl")
  fi
done

if wanted cybersec; then
  say "cybersec (wrapper/ + docs + tui)"
  if (cd wrapper && bit build --release >/tmp/cybersec.log 2>&1) && [ -x wrapper/cache/build/release/cybersec ]; then
    cp wrapper/cache/build/release/cybersec "$DIST/cybersec"; BUILT+=(cybersec)
  else tail -25 /tmp/cybersec.log >&2; fail cybersec; fi
fi

if [ "${#FAILED[@]}" -gt 0 ]; then echo; echo "FAILED: ${FAILED[*]}" >&2; exit 1; fi

# `csec` is the documented short name of cybersecurity-cli
[ -x "$DIST/cybersecurity-cli" ] && cp "$DIST/cybersecurity-cli" "$DIST/csec"

# strip native binaries, record a manifest, create the archive
for f in "$DIST"/*; do case "$f" in *.hl|*.txt) ;; *) strip "$f" 2>/dev/null || true ;; esac; done
( cd "$DIST" && { echo "# cybersecurity-tools pack — $(date -u +%FT%TZ) — ${GITHUB_SHA:-local}"; sha256sum * | grep -v MANIFEST.txt; } > MANIFEST.txt )
rm -f "$ROOT/pack.tar.gz"
tar --owner=0 --group=0 -czf "$ROOT/pack.tar.gz" -C "$DIST" .
( cd "$ROOT" && sha256sum pack.tar.gz > pack.tar.gz.sha256 )
say "pack.tar.gz: ${#BUILT[@]} entries"
tar -tzf "$ROOT/pack.tar.gz" | sed 's|^\./||' | grep -v '^$' | sort | tr '\n' ' '; echo
