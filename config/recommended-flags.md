# Recommended clangd Flags

This document explains the flags used by **cpp-clangd** profiles. Pair CLI flags
with a project `.clangd` file (`config/.clangd.template`) for best results.

## Profile summary

| Profile   | Background index | PCH storage | Result limits | Typical use |
|-----------|------------------|-------------|---------------|-------------|
| `minimal` | off              | memory      | 50 / 50       | Small trees, CI |
| `default` | on               | memory      | 100 / 200     | Same as large |
| `large`   | on               | memory      | 100 / 200     | **Shipped default** |
| `ultra`   | on               | disk        | 50 / 100      | Huge monorepos / low RAM |

## Core flags (large / default)

| Flag | Purpose |
|------|---------|
| `--background-index` | Build a project-wide index asynchronously for references and symbols. |
| `--clang-tidy=0` | Disable clang-tidy on the CLI (often very expensive). Enable via `.clangd` if needed. |
| `--header-insertion=never` | Avoid surprising `#include` rewrites during completion. |
| `--completion-style=detailed` | Richer completion labels for agent and human readability. |
| `--function-arg-placeholders` | Argument placeholders in snippets. |
| `--limit-results=100` | Cap completion/result fan-out. |
| `--limit-references=200` | Cap find-references work. |
| `--pch-storage=memory` | Fast PCH; higher peak RSS. Use `disk` under memory pressure (`ultra`). |
| `--ranking-model=decision_forest` | Better completion ranking when available. |
| `-j=0` | Let clangd choose parallelism (typically based on hardware). |
| `--log=error` | Keep logs quiet for agent sessions. |
| `--pretty` | Pretty-print LSP JSON (debuggable; negligible cost for agent tooling). |
| `--enable-config` | Honor project/user `.clangd` config files. |

## Useful optional flags (not default)

| Flag | When |
|------|------|
| `--compile-commands-dir=<path>` | Compile database lives outside the project root (or multiple DBs). Prefer discovery scripts first. |
| `--query-driver=<glob>` | Cross toolchains (e.g. `**/arm-none-eabi-g++`). Required so clangd trusts non-system compilers. |
| `--config-file=<path>` | Force a specific config file. |
| `--all-scopes-completion` | Broader completion (can be slower). |
| `--header-insertion=iwyu` | Only if you want IWYU-style include insertion (not recommended for agents by default). |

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
