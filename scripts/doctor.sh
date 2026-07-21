#!/usr/bin/env bash
# doctor.sh — one-shot setup + troubleshoot for cpp-agent-lsp.
# Usage:
#   doctor.sh [--start-dir DIR] [--fix-user-lsp] [--write-project-clangd]
#             [--profile large|ultra|minimal] [--json]
# 100% local. Does not require network.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

START_DIR="${PWD}"
FIX_USER_LSP=0
WRITE_CLANGD=0
PROFILE="large"
JSON=0

usage() {
  cat <<'EOF'
Usage: doctor.sh [options]

One-shot health check and guided repair for cpp-agent-lsp.

Options:
  --start-dir DIR         Project to inspect (default: cwd)
  --fix-user-lsp         Write ~/.grok/lsp.json from the selected profile
                          (overrides plugin defaults; safe fix for bad flags)
  --write-project-clangd  Write project .clangd from template for the profile
  --profile NAME          Profile for fixes (default: large)
  --json                  Emit JSON summary
  -h, --help              Show help

Typical recovery after "No LSP servers started successfully":
  ./scripts/doctor.sh --start-dir ~/git/my-cpp-project --fix-user-lsp
  # then restart the Grok session
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --start-dir) START_DIR="${2:-}"; shift 2 ;;
    --fix-user-lsp) FIX_USER_LSP=1; shift ;;
    --write-project-clangd) WRITE_CLANGD=1; shift ;;
    --profile) PROFILE="${2:-large}"; shift 2 ;;
    --json) JSON=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

if [[ ! -d "$START_DIR" ]]; then
  echo "Not a directory: $START_DIR" >&2
  exit 2
fi
START_DIR="$(cd "$START_DIR" && pwd)"

actions=()
level="OK"

echo "=== cpp-agent-lsp doctor ==="
echo "plugin_root: $PLUGIN_ROOT"
echo "start_dir:   $START_DIR"
echo "profile:     $PROFILE"
echo

# 1) Environment validation
echo "--- environment ---"
set +e
env_out="$("${SCRIPT_DIR}/validate-environment.sh" --start-dir "$START_DIR" 2>&1)"
env_rc=$?
set -e
echo "$env_out"
if [[ $env_rc -ne 0 ]]; then
  level="FAIL"
fi
echo

# 2) Probe shipped plugin .lsp.json
echo "--- probe plugin .lsp.json ---"
set +e
probe_plugin="$("${SCRIPT_DIR}/probe-lsp-args.sh" --json --from-lsp-json "${PLUGIN_ROOT}/.lsp.json" 2>&1)"
probe_plugin_rc=$?
set -e
if [[ $probe_plugin_rc -eq 0 ]]; then
  echo "OK: plugin .lsp.json args accepted by local clangd"
else
  level="FAIL"
  echo "FAIL: plugin .lsp.json args rejected by local clangd"
  echo "$probe_plugin"
  actions+=("Upgrade/reinstall cpp-agent-lsp (fixed flags in 1.0.1+) or run: doctor.sh --fix-user-lsp")
fi
echo

# 3) Probe user/project overrides if present
for candidate in "${START_DIR}/.grok/lsp.json" "${HOME}/.grok/lsp.json"; do
  if [[ -f "$candidate" ]]; then
    echo "--- probe $candidate ---"
    set +e
    pout="$("${SCRIPT_DIR}/probe-lsp-args.sh" --json --from-lsp-json "$candidate" 2>&1)"
    prc=$?
    set -e
    if [[ $prc -eq 0 ]]; then
      echo "OK: $candidate"
    else
      [[ "$level" == "OK" ]] && level="WARN"
      echo "FAIL: $candidate"
      echo "$pout"
      actions+=("Fix or remove broken LSP override: $candidate")
    fi
    echo
  fi
done

# 4) Optional fixes
if [[ "$FIX_USER_LSP" -eq 1 ]]; then
  mkdir -p "${HOME}/.grok"
  target="${HOME}/.grok/lsp.json"
  # Write full lsp.json from profile via python
  python3 - "$PLUGIN_ROOT/config/profiles/${PROFILE}.json" "$target" <<'PY'
import json, sys, os, shutil
from pathlib import Path
profile = json.load(open(sys.argv[1]))
target = Path(sys.argv[2])
doc = {
  "clangd": {
    "command": "clangd",
    "args": profile.get("args", []),
    "extensionToLanguage": {
      ".c": "c", ".h": "c",
      ".cc": "cpp", ".cpp": "cpp", ".cxx": "cpp", ".C": "cpp", ".c++": "cpp",
      ".hh": "cpp", ".hpp": "cpp", ".hxx": "cpp", ".h++": "cpp",
      ".ipp": "cpp", ".tcc": "cpp", ".inl": "cpp", ".inc": "cpp",
      ".cppm": "cpp", ".ccm": "cpp", ".ixx": "cpp", ".mxx": "cpp",
      ".cu": "cpp", ".cuh": "cpp"
    },
    "transport": "stdio",
    "startupTimeout": 60000,
    "shutdownTimeout": 10000,
    "restartOnCrash": True,
    "maxRestarts": 3
  }
}
# Prefer absolute clangd if resolve works via env
print(json.dumps(doc, indent=2))
open(sys.argv[2], "w").write(json.dumps(doc, indent=2) + "\n")
print(f"Wrote {sys.argv[2]}", file=sys.stderr)
PY
  # Prefer absolute path when available
  set +e
  abs="$("${SCRIPT_DIR}/resolve-clangd.sh" --json 2>/dev/null)"
  set -e
  if [[ -n "$abs" ]]; then
    path="$(printf '%s' "$abs" | sed -n 's/.*"path":"\([^"]*\)".*/\1/p')"
    if [[ -n "$path" ]]; then
      python3 -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["clangd"]["command"]=sys.argv[2];json.dump(d,open(p,"w"),indent=2);open(p,"a").write("\n")' \
        "$target" "$path"
    fi
  fi
  echo "Wrote user override: $target"
  set +e
  "${SCRIPT_DIR}/probe-lsp-args.sh" --from-lsp-json "$target"
  set -e
  actions+=("Restart Grok so ~/.grok/lsp.json is loaded")
  echo
fi

if [[ "$WRITE_CLANGD" -eq 1 ]]; then
  set +e
  "${SCRIPT_DIR}/generate-clangd-config.sh" --profile "$PROFILE" --dir "$START_DIR" --write --force
  set -e
  actions+=("Project .clangd written under $START_DIR")
  echo
fi

# 5) Grok config hints (informational)
echo "--- grok config hints ---"
cfg="${HOME}/.grok/config.toml"
if [[ -f "$cfg" ]]; then
  if grep -q 'cpp-agent-lsp' "$cfg" 2>/dev/null; then
    echo "OK: cpp-agent-lsp mentioned in ~/.grok/config.toml"
  else
    [[ "$level" == "OK" ]] && level="WARN"
    echo "WARN: cpp-agent-lsp not found in [plugins].enabled — add it and restart Grok"
    actions+=('Add "cpp-agent-lsp" to [plugins].enabled in ~/.grok/config.toml')
  fi
  if grep -q 'lsp_tools\s*=\s*true' "$cfg" 2>/dev/null; then
    echo "OK: lsp_tools = true"
  else
    [[ "$level" == "OK" ]] && level="WARN"
    echo "WARN: lsp_tools not true — active lsp tool needs [features] lsp_tools = true"
    actions+=("Set [features] lsp_tools = true in ~/.grok/config.toml")
  fi
else
  echo "INFO: no ~/.grok/config.toml (non-Grok host or fresh install)"
fi
echo

echo "=== summary: $level ==="
if [[ ${#actions[@]} -gt 0 ]]; then
  echo "next actions:"
  for a in "${actions[@]}"; do
    echo "  - $a"
  done
else
  echo "No automatic actions required. If Grok lsp still fails, restart the session."
fi
echo "========================="

if [[ "$JSON" -eq 1 ]]; then
  # lightweight json via python
  python3 - "$level" "${actions[@]+${actions[@]}}" <<'PY' || true
import json, sys
level = sys.argv[1]
actions = sys.argv[2:]
print(json.dumps({"level": level, "actions": actions}))
PY
fi

[[ "$level" == "FAIL" ]] && exit 1
exit 0
