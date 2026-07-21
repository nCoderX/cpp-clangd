# Changelog

## 1.0.0 — 2026-07-21

### Added

- Initial public release of **cpp-clangd** for Grok Build.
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
