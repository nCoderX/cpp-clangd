---
name: cpp-agent-lsp
description: >
  Router skill for the cpp-agent-lsp plugin — high-performance local C++ language
  intelligence via clangd for Grok Build and other agents. Use when working on
  C/C++ code, when go-to-definition/references/hover/diagnostics fail, when the
  user mentions clangd, compile_commands.json, C++ LSP, IntelliSense, multi-repo
  C++ workspaces, or runs /cpp-agent-lsp. Points to setup, compile-commands,
  diagnose, optimize, and multi-repo skills.
---

# cpp-agent-lsp (router)

Privacy-first C++ language server integration powered by **local clangd**.
No network, no telemetry. Default performance profile: **large**.

## Plugin roots

```bash
PLUGIN_ROOT="${GROK_PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}"
# If empty, resolve from this skill's plugin checkout, e.g.:
# PLUGIN_ROOT=/path/to/cpp-agent-lsp
SCRIPTS="${PLUGIN_ROOT}/scripts"
```

## Quick health check

```bash
"$SCRIPTS/validate-environment.sh" --start-dir "$PWD"
"$SCRIPTS/doctor.sh" --start-dir "$PWD"          # guided summary
"$SCRIPTS/probe-lsp-args.sh" --profile large     # flags must initialize
```

Interpret:

| Level | Action |
|-------|--------|
| FAIL (no clangd) | Load **setup-clangd** |
| FAIL (LSP args probe) | `doctor.sh --fix-user-lsp` then restart Grok; see **diagnose-cpp-lsp** symptom H |
| WARN (no compile DB) | Load **generate-compile-commands** |
| WARN (huge TU count) | Load **optimize-for-large-codebase** (ultra) |
| Multi-root / monorepo pain | Load **multi-repo-setup** |
| Symbols wrong / slow / missing | Load **diagnose-cpp-lsp** |

## Capability map

| Need | Skill |
|------|--------|
| Install/verify clangd, enable Grok `lsp_tools`, first-time setup | `setup-clangd` |
| Create/refresh `compile_commands.json` | `generate-compile-commands` |
| Deep troubleshooting | `diagnose-cpp-lsp` |
| Large monorepo performance | `optimize-for-large-codebase` |
| Multi-repo / multi-root layout | `multi-repo-setup` |

## Grok Build essentials

1. Plugin installed and **trusted** (`grok plugin install … --trust`).
2. Plugin **enabled** in `~/.grok/config.toml` → `[plugins].enabled`.
3. For the active `lsp` tool: `[features] lsp_tools = true` (or `GROK_LSP_TOOLS=1`).
4. Passive plugin ships `.lsp.json` with the **large** profile. Project/user `lsp.json` always wins if present.
5. clangd finds projects via `compile_commands.json`, `compile_flags.txt`, and `.clangd` — not via undocumented client `rootMarkers` unless proven supported (see `docs/GROK-BUILD-LIMITATIONS.md`).

## Success checklist

- [ ] `clangd --version` ≥ 18 (prefer ≥ 20)
- [ ] `probe-lsp-args.sh` / doctor reports LSP initialize OK
- [ ] Valid `compile_commands.json` (or deliberate `compile_flags.txt`)
- [ ] Plugin enabled + trusted
- [ ] `lsp_tools` enabled when active queries are needed
- [ ] Hover / go-to-definition work on a known symbol after index warms up

## Privacy

All tools run locally. Do not configure remote endpoints unless the user explicitly wants a self-hosted remote index.
