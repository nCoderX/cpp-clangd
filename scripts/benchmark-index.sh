#!/usr/bin/env bash
# benchmark-index.sh — optional local probe of clangd startup / single-file check.
# Usage:
#   benchmark-index.sh [--file path/to/source.cpp] [start-dir]
# 100% local. Does not require network. Requires clangd.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
START_DIR="${PWD}"
FILE=""

usage() {
  cat <<'EOF'
Usage: benchmark-index.sh [--file source.cpp] [start-dir]

Times `clangd --check=<file>` when possible. Useful as a coarse health signal,
not a full index benchmark.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --file) FILE="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) START_DIR="$1"; shift ;;
  esac
done

START_DIR="$(cd "$START_DIR" && pwd)"

set +e
resolve_out="$("${SCRIPT_DIR}/resolve-clangd.sh" --json "$START_DIR")"
rc=$?
set -e
if [[ $rc -ne 0 ]]; then
  echo "clangd not available; cannot benchmark." >&2
  exit 1
fi
clangd_path="$(printf '%s' "$resolve_out" | sed -n 's/.*"path":"\([^"]*\)".*/\1/p')"

if [[ -z "$FILE" ]]; then
  # Pick a sample source under start dir (shallow)
  FILE="$(find "$START_DIR" -maxdepth 4 \( -name '*.cpp' -o -name '*.cc' -o -name '*.cxx' -o -name '*.c' \) \
    ! -path '*/build/*' ! -path '*/.git/*' ! -path '*/vcpkg/*' 2>/dev/null | head -n1 || true)"
fi

if [[ -z "$FILE" || ! -f "$FILE" ]]; then
  echo "No source file found for --check. Pass --file path/to/file.cpp" >&2
  exit 1
fi

echo "clangd: $clangd_path"
echo "file:   $FILE"
echo "Running: clangd --check=$FILE  (this may take a while on cold caches)"

start=$(date +%s.%N)
set +e
"$clangd_path" --check="$FILE" --enable-config --log=error >/tmp/cpp-agent-lsp-bench.out 2>/tmp/cpp-agent-lsp-bench.err
rc=$?
set -e
end=$(date +%s.%N)

# bash may lack bc; use awk
elapsed=$(awk -v s="$start" -v e="$end" 'BEGIN{printf "%.3f", e-s}')
echo "exit_code: $rc"
echo "elapsed_sec: $elapsed"
if [[ $rc -ne 0 ]]; then
  echo "stderr (tail):"
  tail -n 20 /tmp/cpp-agent-lsp-bench.err 2>/dev/null || true
  exit "$rc"
fi
echo "OK"
exit 0
