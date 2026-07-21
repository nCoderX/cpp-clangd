#!/usr/bin/env bash
# validate-environment.sh — environment health for cpp-agent-lsp (local only).
# Usage:
#   validate-environment.sh [--json] [--quiet] [--hook] [--start-dir DIR]
# Exit codes: 0 = OK or WARN (usable), 1 = FAIL (missing clangd or critical issue)
# Hooks should call with --hook and tolerate non-zero: `... || true`

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

JSON=0
QUIET=0
HOOK=0
START_DIR="${PWD}"
ULTRA_ENTRY_THRESHOLD=8000

usage() {
  cat <<'EOF'
Usage: validate-environment.sh [--json] [--quiet] [--hook] [--start-dir DIR]

Checks:
  - clangd binary (resolve-clangd.sh)
  - compile_commands.json / compile_flags.txt (find-compile-commands.sh)
  - optional .clangd presence
  - large-project heuristic (suggest ultra profile)
  - LSP args probe (plugin/user/project .lsp.json must initialize)

--hook: compact one-line output for SessionStart

For guided repair: scripts/doctor.sh --start-dir DIR [--fix-user-lsp]
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --json) JSON=1; shift ;;
    --quiet) QUIET=1; shift ;;
    --hook) HOOK=1; QUIET=1; shift ;;
    --start-dir) START_DIR="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

if [[ ! -d "$START_DIR" ]]; then
  echo "Not a directory: $START_DIR" >&2
  exit 2
fi
START_DIR="$(cd "$START_DIR" && pwd)"

level="OK"
messages=()
clangd_path=""
clangd_major=""
db_path=""
db_kind=""
db_entries=0
suggest_ultra=false

# --- clangd ---
resolve_out=""
resolve_rc=0
set +e
resolve_out="$("${SCRIPT_DIR}/resolve-clangd.sh" --json "$START_DIR" 2>/dev/null)"
resolve_rc=$?
set -e

if [[ $resolve_rc -ne 0 || -z "$resolve_out" ]]; then
  level="FAIL"
  messages+=("clangd not found on PATH or known locations. Run setup-clangd skill or install clangd >= 18.")
else
  # naive parse
  clangd_path="$(printf '%s' "$resolve_out" | sed -n 's/.*"path":"\([^"]*\)".*/\1/p')"
  clangd_major="$(printf '%s' "$resolve_out" | sed -n 's/.*"major":\([0-9]*\).*/\1/p')"
  if [[ -n "$clangd_major" && "$clangd_major" -lt 18 ]]; then
    [[ "$level" == "OK" ]] && level="WARN"
    messages+=("clangd major ${clangd_major} < 18; upgrade recommended (prefer >= 20).")
  elif [[ -n "$clangd_major" && "$clangd_major" -lt 20 ]]; then
    messages+=("clangd ${clangd_major} OK; >= 20 preferred for modern C++.")
  else
    messages+=("clangd OK (${clangd_path}).")
  fi
fi

# --- compile database ---
find_out=""
find_rc=0
set +e
find_out="$("${SCRIPT_DIR}/find-compile-commands.sh" --json "$START_DIR" 2>/dev/null)"
find_rc=$?
set -e

if [[ $find_rc -ne 0 ]]; then
  if [[ "$level" != "FAIL" ]]; then
    level="WARN"
  fi
  messages+=("No compile_commands.json or compile_flags.txt found. Use generate-compile-commands skill.")
else
  db_path="$(printf '%s' "$find_out" | sed -n 's/.*"path":"\([^"]*\)".*/\1/p')"
  db_kind="$(printf '%s' "$find_out" | sed -n 's/.*"kind":"\([^"]*\)".*/\1/p')"
  db_entries="$(printf '%s' "$find_out" | sed -n 's/.*"entries":\([0-9]*\).*/\1/p')"
  db_entries="${db_entries:-0}"
  messages+=("Compile database: ${db_kind} at ${db_path} (entries≈${db_entries}).")
  if [[ "$db_kind" == "compile_commands" && "$db_entries" -ge "$ULTRA_ENTRY_THRESHOLD" ]]; then
    suggest_ultra=true
    [[ "$level" == "OK" ]] && level="WARN"
    messages+=("Large project heuristic: ≥${ULTRA_ENTRY_THRESHOLD} TUs — consider ultra profile (optimize-for-large-codebase).")
  fi
  if printf '%s' "$find_out" | grep -q 'incomplete\|older than'; then
    [[ "$level" == "OK" ]] && level="WARN"
  fi
fi

# --- .clangd ---
clangd_cfg=""
dir="$START_DIR"
for _ in $(seq 1 16); do
  if [[ -f "${dir}/.clangd" ]]; then
    clangd_cfg="${dir}/.clangd"
    break
  fi
  parent="$(dirname "$dir")"
  [[ "$parent" == "$dir" ]] && break
  dir="$parent"
done
if [[ -n "$clangd_cfg" ]]; then
  messages+=("Found .clangd at ${clangd_cfg}.")
else
  messages+=("No .clangd found (optional). Generate with: scripts/generate-clangd-config.sh")
fi

# --- LSP args probe (plugin + overrides) ---
# Catches fatal flag sets that still leave resolve-clangd "OK" (e.g. -j=0 on clangd 23).
lsp_probe_ok=true
lsp_probe_detail=""
if [[ -x "${SCRIPT_DIR}/probe-lsp-args.sh" && -n "$clangd_path" ]]; then
  probe_target=""
  # Prefer highest-priority Grok override if present (project > user > plugin)
  if [[ -f "${START_DIR}/.grok/lsp.json" ]]; then
    probe_target="${START_DIR}/.grok/lsp.json"
  elif [[ -f "${HOME}/.grok/lsp.json" ]]; then
    probe_target="${HOME}/.grok/lsp.json"
  elif [[ -f "${PLUGIN_ROOT}/.lsp.json" ]]; then
    probe_target="${PLUGIN_ROOT}/.lsp.json"
  fi
  if [[ -n "$probe_target" ]]; then
    set +e
    probe_json="$("${SCRIPT_DIR}/probe-lsp-args.sh" --json --from-lsp-json "$probe_target" 2>/dev/null)"
    probe_rc=$?
    set -e
    if [[ $probe_rc -ne 0 ]]; then
      lsp_probe_ok=false
      level="FAIL"
      err="$(printf '%s' "$probe_json" | sed -n 's/.*"error":"\([^"]*\)".*/\1/p')"
      messages+=("LSP args probe FAILED for ${probe_target}: ${err:-initialize failed}. Run scripts/doctor.sh --fix-user-lsp")
      lsp_probe_detail="${probe_target}"
    else
      messages+=("LSP args probe OK (${probe_target}).")
      lsp_probe_detail="${probe_target}"
    fi
  fi
fi

# --- Grok hints (informational) ---
if [[ -n "${GROK_PLUGIN_ROOT:-}${CLAUDE_PLUGIN_ROOT:-}" ]]; then
  messages+=("Plugin root detected (GROK/CLAUDE_PLUGIN_ROOT).")
fi

msg_join() {
  local IFS='; '
  echo "${messages[*]}"
}

if [[ "$HOOK" -eq 1 ]]; then
  case "$level" in
    OK)   echo "cpp-agent-lsp: OK — clangd ready; compile DB ${db_kind:-none}; lsp-args OK" ;;
    WARN) echo "cpp-agent-lsp: WARN — $(msg_join)" ;;
    FAIL) echo "cpp-agent-lsp: FAIL — $(msg_join)" ;;
  esac
  [[ "$level" == "FAIL" ]] && exit 1
  exit 0
fi

if [[ "$JSON" -eq 1 ]]; then
  # Build messages JSON array simply
  msgs_json="["
  first=1
  for m in "${messages[@]}"; do
    m_esc=${m//\\/\\\\}; m_esc=${m_esc//\"/\\\"}
    if [[ $first -eq 1 ]]; then first=0; else msgs_json+=","; fi
    msgs_json+="\"${m_esc}\""
  done
  msgs_json+="]"
  printf '{"level":"%s","clangd_path":"%s","clangd_major":%s,"db_path":"%s","db_kind":"%s","db_entries":%s,"suggest_ultra":%s,"lsp_probe_ok":%s,"lsp_probe_source":"%s","messages":%s,"plugin_root":"%s"}\n' \
    "$level" \
    "${clangd_path//\"/\\\"}" \
    "${clangd_major:-null}" \
    "${db_path//\"/\\\"}" \
    "${db_kind}" \
    "${db_entries}" \
    "$suggest_ultra" \
    "$lsp_probe_ok" \
    "${lsp_probe_detail//\"/\\\"}" \
    "$msgs_json" \
    "${PLUGIN_ROOT//\"/\\\"}"
else
  if [[ "$QUIET" -eq 0 ]]; then
    echo "=== cpp-agent-lsp environment ==="
    echo "level: $level"
    echo "start_dir: $START_DIR"
    echo "plugin_root: $PLUGIN_ROOT"
    [[ -n "$clangd_path" ]] && echo "clangd: $clangd_path (major ${clangd_major:-?})"
    [[ -n "$db_path" ]] && echo "database: $db_path ($db_kind, entries≈$db_entries)"
    [[ -n "$lsp_probe_detail" ]] && echo "lsp_args: $lsp_probe_detail (ok=$lsp_probe_ok)"
    [[ "$suggest_ultra" == true ]] && echo "suggest_profile: ultra"
    echo "messages:"
    for m in "${messages[@]}"; do
      echo "  - $m"
    done
    if [[ "$level" == "FAIL" ]]; then
      echo "repair: ${PLUGIN_ROOT}/scripts/doctor.sh --start-dir \"${START_DIR}\" --fix-user-lsp"
    fi
    echo "=============================="
  else
    echo "level: $level"
    msg_join
  fi
fi

[[ "$level" == "FAIL" ]] && exit 1
exit 0
