# Validation checklist (success criteria)

| Criterion | Evidence | Pass? |
|-----------|----------|-------|
| Install from GitHub or local path | `grok plugin install nCoderX/cpp-agent-lsp --trust` | |
| `grok plugin validate` clean | CLI output | |
| Default large profile in `.lsp.json` | File review | |
| Only documented LSP keys shipped | `.lsp.json` + GROK-BUILD-LIMITATIONS.md | |
| Multi-repo discovery script works | `find-compile-commands.sh` on real tree | |
| Missing clangd → clear guidance | `resolve-clangd.sh` / setup-clangd skill | |
| Missing DB → clear guidance | validate WARN + generate skill | |
| Ultra profile available | `config/profiles/ultra.json` + optimize skill | |
| Portable core documented | PORTING.md + examples | |
| Privacy: no network in scripts/hooks | smoke-test grep | |
| GitHub repo public | https://github.com/nCoderX/cpp-agent-lsp | |
| Skills cover setup/generate/diagnose/optimize/multi-repo | `skills/` tree | |

## Agent success path

1. User installs plugin + clangd + enables `lsp_tools`  
2. Project has `compile_commands.json`  
3. go-to-definition / hover / references work after index warm-up  
4. Failures produce skill-guided recovery, not silent breakage  
