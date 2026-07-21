# Probe: Grok LSP schema (undocumented fields)

## Goal

Determine whether undocumented keys (especially `rootMarkers`) are safe/useful
to ship in plugin `.lsp.json`.

## Principles

1. A green `grok plugin validate` is **necessary but not sufficient**.  
2. Do not ship keys that are undocumented **and** unproven at runtime.  
3. Record results in `docs/GROK-BUILD-LIMITATIONS.md`.

## Procedure

### A. Baseline

```bash
cd /path/to/cpp-agent-lsp
cp .lsp.json /tmp/cpp-agent-lsp-lsp.baseline.json
grok plugin validate .
```

### B. rootMarkers candidate

Create a temporary override (do not commit):

```bash
python3 - <<'PY'
import json
from pathlib import Path
p = Path('.lsp.json')
data = json.loads(p.read_text())
data['clangd']['rootMarkers'] = [
  'compile_commands.json',
  'compile_flags.txt',
  '.clangd',
  'CMakeLists.txt',
  'meson.build',
  'BUILD',
  'BUILD.bazel',
  '.git',
]
p.write_text(json.dumps(data, indent=2) + '\n')
print('wrote rootMarkers probe into .lsp.json')
PY
grok plugin validate .
# Note pass/fail. Restore baseline afterwards.
cp /tmp/cpp-agent-lsp-lsp.baseline.json .lsp.json
```

### C. Runtime (when available)

With plugin installed and `lsp_tools` on:

1. Open a nested C++ monorepo.  
2. Observe whether behavior changes with/without `rootMarkers`.  
3. Check Grok logs for unknown-field warnings / `LspServerFailed`.  

If no behavioral difference and no docs: **do not ship**.

### D. Record

Update the table in `docs/GROK-BUILD-LIMITATIONS.md` with:

- Date  
- Grok version (`~/.grok/version.json` or `grok --version`)  
- Result  
