#!/usr/bin/env bash
# probe-lsp-args.sh — verify clangd accepts a flag set and answers LSP initialize.
# Usage:
#   probe-lsp-args.sh [--json] [--clangd PATH] [--timeout SEC] [--] [args...]
#   probe-lsp-args.sh --profile large|ultra|minimal|default
#   probe-lsp-args.sh --from-lsp-json PATH   # read .lsp.json clangd.args
# Exit: 0 = initialize OK, 1 = start/init failed, 2 = usage
# 100% local.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

JSON=0
CLANGD_BIN=""
TIMEOUT_SEC=8
PROFILE=""
LSP_JSON=""
ARGS=()

usage() {
  cat <<'EOF'
Usage: probe-lsp-args.sh [options] [--] [clangd-args...]

Probes whether local clangd starts with the given flags and responds to
LSP "initialize". Catches fatal flag mistakes (e.g. -j=0, bare
--function-arg-placeholders on clangd 18+).

Options:
  --profile NAME       Use args from config/profiles/NAME.json
  --from-lsp-json PATH Read "clangd".args from an .lsp.json file
  --clangd PATH        clangd binary (default: resolve-clangd.sh)
  --timeout SEC        Max seconds to wait for initialize (default: 8)
  --json               Machine-readable one-line JSON result
  -h, --help           Show help

Examples:
  probe-lsp-args.sh --profile large
  probe-lsp-args.sh --from-lsp-json .lsp.json
  probe-lsp-args.sh -- --background-index --function-arg-placeholders=1
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --json) JSON=1; shift ;;
    --clangd) CLANGD_BIN="${2:-}"; shift 2 ;;
    --timeout) TIMEOUT_SEC="${2:-8}"; shift 2 ;;
    --profile) PROFILE="${2:-}"; shift 2 ;;
    --from-lsp-json) LSP_JSON="${2:-}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    --) shift; ARGS+=("$@"); break ;;
    -*)
      # treat unknown leading dash as start of clangd args if not an option we know
      ARGS+=("$@")
      break
      ;;
    *)
      ARGS+=("$1"); shift ;;
  esac
done

if [[ -n "$PROFILE" ]]; then
  PROFILE_FILE="${PLUGIN_ROOT}/config/profiles/${PROFILE}.json"
  if [[ ! -f "$PROFILE_FILE" ]]; then
    echo "Unknown profile: $PROFILE" >&2
    exit 2
  fi
  if ! command -v python3 >/dev/null 2>&1; then
    echo "python3 required to load profile" >&2
    exit 2
  fi
  mapfile -t ARGS < <(python3 - "$PROFILE_FILE" <<'PY'
import json, sys
for a in json.load(open(sys.argv[1])).get("args", []):
    print(a)
PY
)
fi

if [[ -n "$LSP_JSON" ]]; then
  if [[ ! -f "$LSP_JSON" ]]; then
    echo "Not found: $LSP_JSON" >&2
    exit 2
  fi
  if ! command -v python3 >/dev/null 2>&1; then
    echo "python3 required to load lsp.json" >&2
    exit 2
  fi
  mapfile -t ARGS < <(python3 - "$LSP_JSON" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
# allow either {"clangd":{"args":[]}} or {"args":[]}
args = []
if isinstance(doc, dict):
    if "clangd" in doc and isinstance(doc["clangd"], dict):
        args = doc["clangd"].get("args") or []
        cmd = doc["clangd"].get("command")
        if cmd and not __import__("os").environ.get("CLANGD_FROM_JSON_DONE"):
            pass
    elif "args" in doc:
        args = doc.get("args") or []
for a in args:
    print(a)
# also print command marker for shell? keep separate
cmd = None
if isinstance(doc, dict) and isinstance(doc.get("clangd"), dict):
    cmd = doc["clangd"].get("command")
if cmd:
    open("/dev/stderr","w").write("")  # no-op; command handled below via env file
print(cmd or "", file=__import__("sys").stderr) if False else None
PY
)
  # Extract command if present
  CMD_FROM_JSON="$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));c=(d.get("clangd") or {}).get("command");print(c or "")' "$LSP_JSON")"
  if [[ -n "$CMD_FROM_JSON" && -z "$CLANGD_BIN" ]]; then
    CLANGD_BIN="$CMD_FROM_JSON"
  fi
fi

if [[ -z "$CLANGD_BIN" ]]; then
  set +e
  resolve_out="$("${SCRIPT_DIR}/resolve-clangd.sh" --json 2>/dev/null)"
  resolve_rc=$?
  set -e
  if [[ $resolve_rc -ne 0 || -z "$resolve_out" ]]; then
    if [[ "$JSON" -eq 1 ]]; then
      echo '{"ok":false,"error":"clangd not found"}'
    else
      echo "FAIL: clangd not found (install clangd >= 18)" >&2
    fi
    exit 1
  fi
  CLANGD_BIN="$(printf '%s' "$resolve_out" | sed -n 's/.*"path":"\([^"]*\)".*/\1/p')"
fi

if [[ ! -x "$CLANGD_BIN" ]] && ! command -v "$CLANGD_BIN" >/dev/null 2>&1; then
  if [[ "$JSON" -eq 1 ]]; then
    printf '{"ok":false,"error":"clangd not executable","clangd":"%s"}\n' "${CLANGD_BIN//\"/\\\"}"
  else
    echo "FAIL: not executable: $CLANGD_BIN" >&2
  fi
  exit 1
fi

# Known-bad patterns (quick fail with clear message before spawn)
for a in "${ARGS[@]+"${ARGS[@]}"}"; do
  case "$a" in
    -j=0|--jobs=0)
      msg="Fatal flag $a: clangd 18+ rejects zero worker threads. Omit -j or use -j=N (N>=1)."
      if [[ "$JSON" -eq 1 ]]; then
        printf '{"ok":false,"error":"%s","flag":"%s"}\n' "${msg//\"/\\\"}" "$a"
      else
        echo "FAIL: $msg" >&2
      fi
      exit 1
      ;;
    --function-arg-placeholders)
      msg="Fatal flag --function-arg-placeholders without value. Use --function-arg-placeholders=1 (or =0)."
      if [[ "$JSON" -eq 1 ]]; then
        printf '{"ok":false,"error":"%s","flag":"%s"}\n' "${msg//\"/\\\"}" "$a"
      else
        echo "FAIL: $msg" >&2
      fi
      exit 1
      ;;
  esac
done

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 required for LSP initialize probe" >&2
  exit 2
fi

# Run initialize handshake
result="$(
  CLANGD_BIN="$CLANGD_BIN" TIMEOUT_SEC="$TIMEOUT_SEC" python3 - "${ARGS[@]+"${ARGS[@]}"}" <<'PY'
import json, os, subprocess, sys, time

clangd = os.environ["CLANGD_BIN"]
timeout = float(os.environ.get("TIMEOUT_SEC", "8"))
args = sys.argv[1:]
cmd = [clangd, *args]
proc = subprocess.Popen(
    cmd,
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
)

def send(msg: dict) -> None:
    body = json.dumps(msg)
    data = f"Content-Length: {len(body)}\r\n\r\n{body}".encode()
    assert proc.stdin is not None
    proc.stdin.write(data)
    proc.stdin.flush()

def read_message(deadline: float):
    assert proc.stdout is not None
    buf = b""
    while b"\r\n\r\n" not in buf:
        if time.time() > deadline:
            return None, "timeout waiting for headers"
        if proc.poll() is not None:
            err = proc.stderr.read().decode(errors="replace") if proc.stderr else ""
            return None, f"clangd exited {proc.returncode}: {err.strip()[:400]}"
        chunk = os.read(proc.stdout.fileno(), 4096)
        if not chunk:
            time.sleep(0.01)
            continue
        buf += chunk
    header, rest = buf.split(b"\r\n\r\n", 1)
    length = None
    for line in header.split(b"\r\n"):
        if line.lower().startswith(b"content-length:"):
            length = int(line.split(b":", 1)[1].strip())
    if length is None:
        return None, "missing Content-Length"
    body = rest
    while len(body) < length:
        if time.time() > deadline:
            return None, "timeout waiting for body"
        body += os.read(proc.stdout.fileno(), length - len(body))
    try:
        return json.loads(body.decode()), None
    except Exception as e:
        return None, f"bad json: {e}"

deadline = time.time() + timeout
try:
    send({
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {
            "processId": os.getpid(),
            "rootUri": None,
            "capabilities": {},
            "clientInfo": {"name": "cpp-agent-lsp-probe", "version": "1"},
        },
    })
    msg, err = read_message(deadline)
    if err or not msg or "result" not in msg:
        # drain stderr
        try:
            proc.kill()
        except Exception:
            pass
        err_txt = err or "no initialize result"
        if proc.stderr:
            se = proc.stderr.read().decode(errors="replace").strip()
            if se:
                err_txt = f"{err_txt} | stderr: {se[:400]}"
        print(json.dumps({"ok": False, "error": err_txt, "clangd": clangd, "args": args}))
        sys.exit(0)
    info = (msg.get("result") or {}).get("serverInfo") or {}
    try:
        send({"jsonrpc": "2.0", "id": 2, "method": "shutdown", "params": None})
        send({"jsonrpc": "2.0", "method": "exit"})
        proc.wait(timeout=2)
    except Exception:
        proc.kill()
    print(json.dumps({
        "ok": True,
        "clangd": clangd,
        "serverInfo": info,
        "args": args,
    }))
except Exception as e:
    try:
        proc.kill()
    except Exception:
        pass
    se = ""
    try:
        se = proc.stderr.read().decode(errors="replace") if proc.stderr else ""
    except Exception:
        pass
    print(json.dumps({
        "ok": False,
        "error": str(e) + (f" | stderr: {se[:400]}" if se else ""),
        "clangd": clangd,
        "args": args,
    }))
PY
)"

ok="$(printf '%s' "$result" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("ok", False))')"
if [[ "$JSON" -eq 1 ]]; then
  echo "$result"
else
  if [[ "$ok" == "True" ]]; then
    ver="$(printf '%s' "$result" | python3 -c 'import json,sys;d=json.load(sys.stdin);print((d.get("serverInfo") or {}).get("version") or "ok")')"
    echo "OK: clangd initialize succeeded ($CLANGD_BIN)"
    echo "    server: $ver"
    echo "    args: ${ARGS[*]:-<none>}"
  else
    err="$(printf '%s' "$result" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("error","unknown"))')"
    echo "FAIL: clangd initialize failed ($CLANGD_BIN)" >&2
    echo "      $err" >&2
    echo "      args: ${ARGS[*]:-<none>}" >&2
    echo "Hint: run with --profile large after upgrading the plugin, or fix flags in lsp.json." >&2
  fi
fi

if [[ "$ok" == "True" ]]; then
  exit 0
fi
exit 1
