#!/usr/bin/env bash
# resolve-clangd.sh — locate a usable clangd binary (100% local, no network).
# Usage:
#   resolve-clangd.sh [--json] [--min-version N] [start-dir]
# Exit: 0 if found (and version OK when --min-version set), 1 otherwise.

set -euo pipefail

JSON=0
MIN_VERSION=""
START_DIR="${PWD}"

usage() {
  cat <<'EOF'
Usage: resolve-clangd.sh [--json] [--min-version N] [start-dir]

Search order:
  1. $CLANGD_PATH (if set and executable)
  2. <start-dir>/.tools/clangd, <start-dir>/tools/clangd, <start-dir>/bin/clangd
  3. command -v clangd
  4. Common system/LLVM install locations

Prints path (and version). With --json: {"path","version","major","ok":bool,"message"}
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --json) JSON=1; shift ;;
    --min-version) MIN_VERSION="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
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

candidates=()

if [[ -n "${CLANGD_PATH:-}" ]]; then
  candidates+=("$CLANGD_PATH")
fi

for rel in .tools/clangd tools/clangd bin/clangd; do
  candidates+=("${START_DIR}/${rel}")
done

if command -v clangd >/dev/null 2>&1; then
  candidates+=("$(command -v clangd)")
fi

# Common locations (Linux / macOS / custom LLVM)
for p in \
  /usr/bin/clangd \
  /usr/local/bin/clangd \
  /opt/homebrew/bin/clangd \
  /opt/homebrew/opt/llvm/bin/clangd \
  /usr/local/opt/llvm/bin/clangd \
  /opt/llvm/bin/clangd
do
  candidates+=("$p")
done

# Versioned LLVM packages on Debian/Ubuntu
shopt -s nullglob
for p in /usr/lib/llvm-*/bin/clangd /usr/lib/llvm/bin/clangd; do
  candidates+=("$p")
done
shopt -u nullglob

# Deduplicate while preserving order
declare -A seen=()
unique=()
for c in "${candidates[@]}"; do
  [[ -z "$c" ]] && continue
  if [[ -z "${seen[$c]+x}" ]]; then
    seen[$c]=1
    unique+=("$c")
  fi
done

parse_version() {
  local out major
  out="$1"
  # Typical: "clangd version 18.1.8" or "Ubuntu clangd version 19.1.0-..."
  if [[ "$out" =~ ([0-9]+)\.[0-9]+ ]]; then
    major="${BASH_REMATCH[1]}"
  else
    major=""
  fi
  printf '%s' "$major"
}

emit() {
  local path="$1" version_line="$2" major="$3" ok="$4" message="$5"
  if [[ "$JSON" -eq 1 ]]; then
    # Minimal JSON without requiring jq
    path_esc=${path//\\/\\\\}; path_esc=${path_esc//\"/\\\"}
    ver_esc=${version_line//\\/\\\\}; ver_esc=${ver_esc//\"/\\\"}
    msg_esc=${message//\\/\\\\}; msg_esc=${msg_esc//\"/\\\"}
    printf '{"path":"%s","version":"%s","major":%s,"ok":%s,"message":"%s"}\n' \
      "$path_esc" "$ver_esc" "${major:-null}" "$ok" "$msg_esc"
  else
    if [[ -n "$path" ]]; then
      echo "path: $path"
      echo "version: $version_line"
      [[ -n "$major" ]] && echo "major: $major"
    fi
    echo "status: $([[ $ok == true ]] && echo OK || echo FAIL)"
    echo "message: $message"
  fi
}

install_hint() {
  cat <<'EOF'
Install clangd (pick one):
  Debian/Ubuntu:  sudo apt install clangd
                  # or a specific LLVM: https://apt.llvm.org/
  Fedora:         sudo dnf install clang-tools-extra
  Arch:           sudo pacman -S clang
  macOS (brew):   brew install llvm   # then ensure clangd is on PATH
  Official:       LLVM GitHub releases (clangd package) — install offline/manually

Recommend clangd >= 18; prefer >= 20 for modern C++.
EOF
}

found_path=""
found_ver=""
found_major=""

for c in "${unique[@]}"; do
  if [[ -x "$c" ]]; then
    ver_out="$("$c" --version 2>/dev/null | head -n1 || true)"
    if [[ -z "$ver_out" ]]; then
      continue
    fi
    major="$(parse_version "$ver_out")"
    found_path="$c"
    found_ver="$ver_out"
    found_major="$major"
    break
  fi
done

if [[ -z "$found_path" ]]; then
  emit "" "" "" false "clangd not found. $(install_hint | tr '\n' ' ')"
  if [[ "$JSON" -eq 0 ]]; then
    install_hint >&2
  fi
  exit 1
fi

ok=true
msg="Found clangd"
if [[ -n "$MIN_VERSION" ]]; then
  if [[ -z "$found_major" ]] || [[ "$found_major" -lt "$MIN_VERSION" ]]; then
    ok=false
    msg="clangd major ${found_major:-unknown} is below required ${MIN_VERSION}"
  fi
elif [[ -n "$found_major" && "$found_major" -lt 18 ]]; then
  ok=true
  msg="clangd ${found_major} works but >= 18 is recommended (>= 20 preferred)"
fi

emit "$found_path" "$found_ver" "$found_major" "$ok" "$msg"
if [[ "$ok" != true ]]; then
  exit 1
fi
exit 0
