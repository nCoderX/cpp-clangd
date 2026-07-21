#!/usr/bin/env bash
# find-compile-commands.sh — robust discovery of compile_commands.json / compile_flags.txt
# Usage:
#   find-compile-commands.sh [--json] [--max-depth N] [start-dir]
# 100% local. Prefer closest valid compile_commands.json.

set -euo pipefail

JSON=0
MAX_DEPTH=6
START_DIR="${PWD}"

usage() {
  cat <<'EOF'
Usage: find-compile-commands.sh [--json] [--max-depth N] [start-dir]

Walks upward from start-dir and checks common build directories for
compile_commands.json. Falls back to compile_flags.txt.

Prints best match. Prefer closest (fewest path hops) valid database.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --json) JSON=1; shift ;;
    --max-depth) MAX_DEPTH="${2:-6}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
    *) START_DIR="$1"; shift ;;
  esac
done

if [[ ! -d "$START_DIR" ]]; then
  echo "Not a directory: $START_DIR" >&2
  exit 2
fi
START_DIR="$(cd "$START_DIR" && pwd)"

is_valid_compile_commands() {
  local f="$1"
  [[ -f "$f" && -s "$f" ]] || return 1
  # Must look like a JSON array of compile commands (lightweight check).
  head -c 4096 "$f" | grep -q '\[' || return 1
  # Prefer files that mention a compiler or file entry.
  if head -c 65536 "$f" | grep -Eq '"file"|"directory"|"command"|"arguments"'; then
    return 0
  fi
  # Empty array or placeholder
  local size
  size=$(wc -c <"$f" | tr -d ' ')
  [[ "$size" -gt 4 ]]
}

count_entries_approx() {
  local f="$1"
  # Approximate number of translation units by counting "file" keys.
  local n
  n=$(grep -o '"file"' "$f" 2>/dev/null | wc -l | tr -d ' ')
  printf '%s' "${n:-0}"
}

BUILD_DIR_NAMES=(
  build
  Build
  BUILD
  out
  Out
  _build
  build-debug
  build-release
  build-ninja
  cmake-build-debug
  cmake-build-release
  cmake-build-relwithdebinfo
  Debug
  Release
  RelWithDebInfo
  MinSizeRel
)

# Collect candidates as: depth|mtime|path|kind
candidates=()

scan_dir_for_db() {
  local dir="$1"
  local depth="$2"
  local f flags

  f="${dir}/compile_commands.json"
  if is_valid_compile_commands "$f"; then
    candidates+=("${depth}|$(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f")|${f}|compile_commands")
  fi

  flags="${dir}/compile_flags.txt"
  if [[ -f "$flags" && -s "$flags" ]]; then
    candidates+=("${depth}|$(stat -c %Y "$flags" 2>/dev/null || stat -f %m "$flags")|${flags}|compile_flags")
  fi

  local name bd
  for name in "${BUILD_DIR_NAMES[@]}"; do
    bd="${dir}/${name}"
    if [[ -d "$bd" ]]; then
      f="${bd}/compile_commands.json"
      if is_valid_compile_commands "$f"; then
        candidates+=("$((depth + 1))|$(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f")|${f}|compile_commands")
      fi
    fi
  done

  # Nested build/* / cmake-build-* one level
  shopt -s nullglob
  local nested
  for nested in "${dir}"/build/*/compile_commands.json \
                "${dir}"/cmake-build-*/compile_commands.json \
                "${dir}"/out/*/compile_commands.json; do
    if is_valid_compile_commands "$nested"; then
      candidates+=("$((depth + 2))|$(stat -c %Y "$nested" 2>/dev/null || stat -f %m "$nested")|${nested}|compile_commands")
    fi
  done
  shopt -u nullglob
}

dir="$START_DIR"
depth=0
while true; do
  scan_dir_for_db "$dir" "$depth"
  parent="$(dirname "$dir")"
  if [[ "$parent" == "$dir" ]]; then
    break
  fi
  # Stop climbing past home unless we already found something? Always climb a bit.
  depth=$((depth + 1))
  if [[ "$depth" -gt 32 ]]; then
    break
  fi
  dir="$parent"
done

if [[ ${#candidates[@]} -eq 0 ]]; then
  if [[ "$JSON" -eq 1 ]]; then
    echo '{"found":false,"path":null,"kind":null,"entries":0,"message":"No compile_commands.json or compile_flags.txt found"}'
  else
    echo "status: FAIL"
    echo "message: No compile_commands.json or compile_flags.txt found under $START_DIR (searched upward and common build dirs)"
  fi
  exit 1
fi

# Prefer compile_commands over compile_flags; then lowest depth; then newest mtime.
best=""
best_score=""
for c in "${candidates[@]}"; do
  IFS='|' read -r d m path kind <<<"$c"
  # score: kind_rank (0 better) * 1e12 + depth * 1e10 - mtime
  kind_rank=0
  [[ "$kind" == "compile_flags" ]] && kind_rank=1
  # Use bash arithmetic carefully with large mtime
  score="${kind_rank}:${d}:$((10000000000 - m))"
  if [[ -z "$best" ]]; then
    best="$c"
    best_score="$score"
    continue
  fi
  IFS=':' read -r bk bd bm <<<"$best_score"
  IFS=':' read -r sk sd sm <<<"$score"
  replace=0
  if [[ "$sk" -lt "$bk" ]]; then replace=1
  elif [[ "$sk" -eq "$bk" && "$sd" -lt "$bd" ]]; then replace=1
  elif [[ "$sk" -eq "$bk" && "$sd" -eq "$bd" && "$sm" -lt "$bm" ]]; then replace=1
  fi
  if [[ "$replace" -eq 1 ]]; then
    best="$c"
    best_score="$score"
  fi
done

IFS='|' read -r depth mtime path kind <<<"$best"
entries=0
stale_hint=""
if [[ "$kind" == "compile_commands" ]]; then
  entries="$(count_entries_approx "$path")"
  # Soft stale heuristic: older than 30 days
  now=$(date +%s)
  age=$((now - mtime))
  if [[ "$age" -gt $((30 * 86400)) ]]; then
    stale_hint="Database mtime is older than 30 days; consider regenerating if build flags changed."
  fi
  if [[ "$entries" -eq 0 ]]; then
    stale_hint="compile_commands.json has zero 'file' entries; it may be incomplete."
  fi
fi

dir_of="$(dirname "$path")"

if [[ "$JSON" -eq 1 ]]; then
  path_esc=${path//\\/\\\\}; path_esc=${path_esc//\"/\\\"}
  dir_esc=${dir_of//\\/\\\\}; dir_esc=${dir_esc//\"/\\\"}
  kind_esc=${kind//\\/\\\\}
  msg="Found ${kind}"
  [[ -n "$stale_hint" ]] && msg="${msg}. ${stale_hint}"
  msg_esc=${msg//\\/\\\\}; msg_esc=${msg_esc//\"/\\\"}
  printf '{"found":true,"path":"%s","directory":"%s","kind":"%s","entries":%s,"depth":%s,"message":"%s"}\n' \
    "$path_esc" "$dir_esc" "$kind_esc" "$entries" "$depth" "$msg_esc"
else
  echo "status: OK"
  echo "kind: $kind"
  echo "path: $path"
  echo "directory: $dir_of"
  echo "depth: $depth"
  [[ "$kind" == "compile_commands" ]] && echo "entries_approx: $entries"
  [[ -n "$stale_hint" ]] && echo "warning: $stale_hint"
fi
exit 0
