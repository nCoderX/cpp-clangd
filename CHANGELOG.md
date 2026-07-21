# Changelog

## 1.1.0 — 2026-07-21

### Changed

- **Renamed** the project and plugin from `cpp-clangd` → **`cpp-agent-lsp`** to
  reflect purpose: **C++ LSP for coding agents** (not a generic IDE-only package).
- GitHub repository: `nCoderX/cpp-agent-lsp`.
- Documentation reframed: **Grok Build is the primary host**; other agents use the
  portable core (`config/`, `scripts/`, `skills/`) via [docs/PORTING.md](docs/PORTING.md).
- Router skill directory: `skills/cpp-agent-lsp/`.

### Migration from cpp-clangd

1. `grok plugin uninstall cpp-clangd --confirm` (if installed under the old name).
2. `grok plugin install nCoderX/cpp-agent-lsp --trust` (or local path).
3. In `~/.grok/config.toml`, replace `"cpp-clangd"` with `"cpp-agent-lsp"` under
   `[plugins].enabled`.
4. Restart the Grok session.

## 1.0.1 — 2026-07-21

### Fixed

- **clangd 18+ startup crash** from shipped LSP flags:
  - `-j=0` is fatal (`A number of worker threads cannot be 0`). Large/ultra no
    longer pass `-j`; clangd uses its default parallelism. Minimal keeps `-j=1`.
  - `--function-arg-placeholders` now requires a value; profiles use
    `--function-arg-placeholders=1`.
- Updated `.lsp.json`, all profiles, docs, and skill snippets to match.

### Added

- `scripts/probe-lsp-args.sh` — verify a flag set with a real LSP `initialize`.
- `scripts/doctor.sh` — one-shot health check + optional `~/.grok/lsp.json` repair.
- `validate-environment.sh` now **probes LSP args** (project/user/plugin) and
  fails loudly with a doctor repair hint when flags would prevent startup.

### Docs

- `config/recommended-flags.md` documents the clangd 18+ flag pitfalls.
- README troubleshooting expanded with “No LSP servers started successfully”.

## 1.0.0 — 2026-07-21

### Added

- Initial public release (published as **cpp-clangd**; renamed in 1.1.0).
- Plugin manifest (`plugin.json`, `.grok-plugin/plugin.json`) and `.lsp.json`
  with **large** performance profile (documented LSP fields only).
- Profiles: `minimal`, `default`, `large`, `ultra`.
- Scripts: `resolve-clangd`, `find-compile-commands`, `validate-environment`,
  `generate-clangd-config`, `benchmark-index` (all offline).
- Skills: router, setup, generate-compile-commands, diagnose, optimize,
  multi-repo-setup.
- SessionStart health hook (fail-open, local only).
- Documentation: README, PORTING, GROK-BUILD-LIMITATIONS, examples, tests.
- MIT license.
