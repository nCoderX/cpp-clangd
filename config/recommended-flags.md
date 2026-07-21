# Recommended clangd Flags

This document explains the flags used by **cpp-agent-lsp** profiles. Pair CLI flags
with a project `.clangd` file (`config/.clangd.template`) for best results.

## Profile summary

| Profile   | Background index | PCH storage | Result limits | Typical use |
|-----------|------------------|-------------|----------------|-------------|
| `minimal` | off              | memory      | 50 / 50        | Small trees, CI |
| `default` | on               | memory      | 100 / 200      | Same as large |
| `large`   | on               | memory      | 100 / 200      | **Shipped default** |
| `ultra`   | on               | disk        | 50 / 100       | Huge monorepos / low RAM |

## Core flags (large / default)

| Flag | Purpose |
|------|---------|
| `--background-index` | Build a project-wide index asynchronously for references and symbols. |
| `--clang-tidy=0` | Disable clang-tidy on the CLI (often very expensive). Enable via `.clangd` if needed. |
| `--header-insertion=never` | Avoid surprising `#include` rewrites during completion. |
| `--completion-style=detailed` | Richer completion labels for agent and human readability. |
| `--function-arg-placeholders=1` | Argument placeholders in snippets (**value required** on clangd 18+). |
| `--limit-results=100` | Cap completion/result fan-out. |
| `--limit-references=200` | Cap find-references work. |
| `--pch-storage=memory` | Fast PCH; higher peak RSS. Use `disk` under memory pressure (`ultra`). |
| `--ranking-model=decision_forest` | Better completion ranking when available. |
| `--log=error` | Keep logs quiet for agent sessions. |
| `--pretty` | Pretty-print LSP JSON (debuggable; negligible cost for agent tooling). |
| `--enable-config` | Honor project/user `.clangd` config files. |

### Parallelism (`-j`)

| Do | Don't |
|----|--------|
| Omit `-j` and let clangd pick a default (shipped **large** / **ultra**) | **`-j=0`** — **fatal** on clangd 18+ (`A number of worker threads cannot be 0`) |
| Use `-j=1` for minimal / CI | Assume `-j=0` means “auto” (that myth is wrong on modern clangd) |
| Use an explicit `-j=N` (e.g. 2–8) when tuning RAM | |

### Placeholders

Always pass a value:

```text
--function-arg-placeholders=1   # enabled
--function-arg-placeholders=0   # disabled
```

A bare `--function-arg-placeholders` **fails startup** on modern clangd.

## Useful optional flags (not default)

| Flag | When |
|------|------|
| `--compile-commands-dir=<path>` | Compile database lives outside the project root (or multiple DBs). Prefer discovery scripts first. |
| `--query-driver=<glob>` | Cross toolchains (e.g. `**/arm-none-eabi-g++`). Required so clangd trusts non-system compilers. |
| `--config-file=<path>` | Force a specific config file. |
| `--all-scopes-completion` | Broader completion (can be slower). |
| `--header-insertion=iwyu` | Only if you want IWYU-style include insertion (not recommended for agents by default). |
| `-j=N` (N≥1) | Cap worker threads under memory pressure. |

## Verify flags against *your* clangd

```bash
./scripts/probe-lsp-args.sh --profile large
./scripts/probe-lsp-args.sh --from-lsp-json .lsp.json
./scripts/doctor.sh --start-dir /path/to/project
```

## Root discovery (clangd-side)

Regardless of client support for `rootMarkers`, clangd itself discovers project
context from (among others):

1. `compile_commands.json` (best)
2. `compile_flags.txt` (lightweight fallback)
3. `.clangd` configuration
4. Source-relative heuristics

Prefer the closest valid `compile_commands.json`. See `scripts/find-compile-commands.sh`.

## Privacy

All flags run a **local** process. This plugin does not enable clangd remote-index
by default. Remote index is optional and can remain fully self-hosted; see README.
