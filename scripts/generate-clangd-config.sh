#!/usr/bin/env bash
# generate-clangd-config.sh — write project .clangd and/or print lsp.json args for a profile.
# Usage:
#   generate-clangd-config.sh --profile large|ultra|minimal|default [--dir DIR] [--write] [--print-lsp-args] [--force]
# 100% local.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROFILE="large"
OUT_DIR="${PWD}"
WRITE=0
PRINT_LSP=0
FORCE=0

usage() {
  cat <<'EOF'
Usage: generate-clangd-config.sh --profile PROFILE [options]

Profiles: default, large, ultra, minimal

Options:
  --dir DIR           Project directory (default: cwd)
  --write             Write .clangd into --dir (from template)
  --print-lsp-args    Print JSON args array for the profile
  --force             Overwrite existing .clangd
  -h, --help          Show help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile) PROFILE="${2:-}"; shift 2 ;;
    --dir) OUT_DIR="${2:-}"; shift 2 ;;
    --write) WRITE=1; shift ;;
    --print-lsp-args) PRINT_LSP=1; shift ;;
    --force) FORCE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

PROFILE_FILE="${PLUGIN_ROOT}/config/profiles/${PROFILE}.json"
if [[ ! -f "$PROFILE_FILE" ]]; then
  echo "Unknown profile: $PROFILE (expected file $PROFILE_FILE)" >&2
  exit 2
fi

if [[ ! -d "$OUT_DIR" ]]; then
  echo "Not a directory: $OUT_DIR" >&2
  exit 2
fi
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

# Extract args array with a small python/json helper if available, else sed fallback
extract_args() {
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$PROFILE_FILE" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
print(json.dumps(p.get("args", [])))
PY
  else
    # Fallback: not perfect JSON pretty, but usable for our hand-written profiles
    echo "[]"
    echo "Warning: python3 not found; cannot extract args cleanly." >&2
  fi
}

if [[ "$PRINT_LSP" -eq 1 ]]; then
  echo "Profile: $PROFILE"
  echo "lsp args JSON:"
  extract_args
  echo
  echo "Example project/user override (.grok/lsp.json or ~/.grok/lsp.json):"
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$PROFILE_FILE" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
doc = {
  "clangd": {
    "command": "clangd",
    "args": p.get("args", []),
    "extensionToLanguage": {
      ".c": "c", ".h": "c",
      ".cc": "cpp", ".cpp": "cpp", ".cxx": "cpp",
      ".hh": "cpp", ".hpp": "cpp", ".hxx": "cpp",
      ".ipp": "cpp", ".cppm": "cpp", ".ixx": "cpp"
    },
    "startupTimeout": 60000,
    "restartOnCrash": True,
    "maxRestarts": 3
  }
}
print(json.dumps(doc, indent=2))
PY
  fi
fi

if [[ "$WRITE" -eq 1 ]]; then
  template="${PLUGIN_ROOT}/config/.clangd.template"
  target="${OUT_DIR}/.clangd"
  if [[ -f "$target" && "$FORCE" -ne 1 ]]; then
    echo "Refusing to overwrite existing $target (use --force)" >&2
    exit 1
  fi
  # Adjust Index.Background for minimal
  if [[ "$PROFILE" == "minimal" ]]; then
    if command -v python3 >/dev/null 2>&1 || true; then
      sed 's/Background: Build/Background: Skip/' "$template" >"$target"
    fi
  else
    cp "$template" "$target"
  fi

  # Optionally inject CompilationDatabase only when the DB is NOT already
  # discoverable at the project root (clangd finds ./compile_commands.json itself).
  set +e
  find_out="$("${SCRIPT_DIR}/find-compile-commands.sh" --json "$OUT_DIR" 2>/dev/null)"
  find_rc=$?
  set -e
  if [[ $find_rc -eq 0 ]]; then
    if command -v python3 >/dev/null 2>&1; then
      db_path="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1]).get("path") or "")' "$find_out")"
      db_dir="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1]).get("directory") or "")' "$find_out")"
      kind="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1]).get("kind") or "")' "$find_out")"
    else
      db_path=""; db_dir=""; kind=""
    fi
    root_db="${OUT_DIR}/compile_commands.json"
    if [[ "$kind" == "compile_commands" && -n "$db_dir" ]]; then
      if [[ -f "$root_db" || -L "$root_db" ]]; then
        echo "Root compile_commands.json present — not pinning CompilationDatabase (clangd will discover it)."
      elif [[ "$db_dir" != "$OUT_DIR" ]]; then
        {
          echo ""
          echo "# Auto-added by generate-clangd-config.sh — compile database directory"
          echo "CompileFlags:"
          echo "  CompilationDatabase: ${db_dir}"
        } >>"$target"
        echo "Linked CompilationDatabase: $db_dir (from $db_path)"
      fi
    fi
  fi

  echo "Wrote $target (profile=$PROFILE)"
  if [[ "$PROFILE" == "ultra" ]]; then
    echo "Tip: ultra also benefits from tighter CLI args in project/user lsp.json — use --print-lsp-args."
  fi
fi

if [[ "$WRITE" -ne 1 && "$PRINT_LSP" -ne 1 ]]; then
  usage
  echo >&2
  echo "Nothing to do: pass --write and/or --print-lsp-args" >&2
  exit 2
fi
