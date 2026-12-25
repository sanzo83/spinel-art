#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"

# Resolve Ruby binary
if [ -n "${RUBY_BIN:-}" ]; then
  RUBY="$RUBY_BIN"
else
  RUBY="$(command -v ruby || true)"
fi

if [ -z "$RUBY" ] || [ ! -x "$RUBY" ]; then
  echo "Error: ruby not found. Set RUBY_BIN=/path/to/ruby." >&2
  exit 1
fi

# Resolve Spinel compiler
if [ -n "${SPINEL_BIN:-}" ]; then
  SPINEL="$SPINEL_BIN"
elif command -v spinel >/dev/null 2>&1; then
  SPINEL="$(command -v spinel)"
elif [ -x "$DIR/../spinel/bin/spinel" ]; then
  SPINEL="$DIR/../spinel/bin/spinel"
else
  echo "Error: spinel compiler not found." >&2
  echo "Add spinel to PATH or set SPINEL_BIN=/path/to/spinel." >&2
  exit 1
fi

# Rebuild binary if missing or outdated
if [ ! -x "$DIR/spinel-art" ] || [ "$DIR/spinel_art.rb" -nt "$DIR/spinel-art" ]; then
  echo "Building spinel-art with $SPINEL..."
  "$SPINEL" "$DIR/spinel_art.rb" -o "$DIR/spinel-art"
fi

echo ">>> CRuby ($("$RUBY" -v))"
CRUBY_OUT="$("$RUBY" "$DIR/spinel_art.rb" bench)"
echo "$CRUBY_OUT"
echo ""
echo ">>> Spinel ($("$SPINEL" --version))"
SPINEL_OUT="$("$DIR/spinel-art" bench)"
echo "$SPINEL_OUT"

CRUBY_TOTAL="$(echo "$CRUBY_OUT" | awk '/^TOTAL:/ {print $2}')"
SPINEL_TOTAL="$(echo "$SPINEL_OUT" | awk '/^TOTAL:/ {print $2}')"

if [ -n "$CRUBY_TOTAL" ] && [ -n "$SPINEL_TOTAL" ]; then
  SPEEDUP="$(awk -v c="$CRUBY_TOTAL" -v s="$SPINEL_TOTAL" 'BEGIN { if (s > 0) printf "%.1f", c / s; else print "inf" }')"
  echo ""
  echo "=== Summary ==="
  echo "CRuby total:  ${CRUBY_TOTAL} ms"
  echo "Spinel total: ${SPINEL_TOTAL} ms"
  echo "Speedup:      ${SPEEDUP}x faster with Spinel"
fi
