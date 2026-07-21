# Porting Guide — cpp-agent-lsp

**cpp-agent-lsp** is a **C++ LSP package for coding agents**. **Grok Build** is
the primary (first-class) host; the same core runs under other agents and generic
LSP clients that can spawn clangd or load markdown skills.

## What to reuse everywhere (core)

| Path | Use |
|------|-----|
| `config/profiles/*.json` | Flag sets for large/ultra/minimal |
| `config/.clangd.template` | Project clangd YAML |
| `config/recommended-flags.md` | Human/agent reference |
| `scripts/*.sh` | Offline discovery & validation |
| `skills/**/SKILL.md` | Agentic playbooks (copy or submodule) |

## What is Grok-specific

| Path | Role |
|------|------|
| `plugin.json`, `.grok-plugin/plugin.json` | Marketplace/plugin metadata |
| `.lsp.json` | Grok LSP server registration |
| `hooks/hooks.json` | Grok SessionStart health line |

---

## Generic LSP clients

Minimum configuration:

```json
{
  "command": "clangd",
  "args": [
    "--background-index",
    "--clang-tidy=0",
    "--header-insertion=never",
    "--completion-style=detailed",
    "--function-arg-placeholders=1",
    "--limit-results=100",
    "--limit-references=200",
    "--pch-storage=memory",
    "--ranking-model=decision_forest",
    "--log=error",
    "--enable-config"
  ]
}
```

Generate from a profile:

```bash
./scripts/generate-clangd-config.sh --profile large --print-lsp-args
```

Ensure:

1. `clangd` on `PATH` (or absolute command)  
2. `compile_commands.json` discoverable from sources  
3. Optional project `.clangd` from the template  

See [examples/generic-lsp-client.md](examples/generic-lsp-client.md).

---

## Claude Code / opencode

1. **Skills**: copy `skills/` into a Claude-compatible skills root  
   (e.g. `.claude/skills/` or a Claude plugin `skills/`).  
2. **LSP**: Claude Code / opencode may use their own LSP or IDE bridge.  
   - If the host supports `.lsp.json` (Grok-compatible plugins), ship this
     repository as a plugin directory.  
   - Otherwise, configure clangd in the host’s settings using profile args.  
3. **Hooks**: optional; translate `hooks/hooks.json` SessionStart to the host’s
   hook schema if desired.  
4. Set `CLAUDE_PLUGIN_ROOT` or document absolute paths so skills find `scripts/`.

See [examples/claude-code-opencode.md](examples/claude-code-opencode.md).

---

## Hermes

Hermes-style agents typically:

1. Load skills as prompt modules — import `skills/*/SKILL.md`.  
2. Shell out to `scripts/validate-environment.sh` during environment bootstrap.  
3. Configure any embedded LSP client with profile args from `config/profiles`.  

No Hermes-specific manifest is shipped in v1; use core + docs.

---

## Pi

Same split as Hermes:

- Skills + scripts as portable tools  
- Launch clangd with **large** args unless the workspace is tiny  
- Prefer project-local `.clangd` for excludes  

---

## Cursor / Continue

- Install **clangd** (or the official clangd VS Code/Cursor extension which
  still uses a local binary).  
- Point the extension at the same flags as `config/profiles/large.json`.  
- Copy useful skills into `.cursor/skills/` if the agent should follow setup
  playbooks.  
- `compile_commands.json` remains the source of truth.

See [examples/cursor-continue.md](examples/cursor-continue.md).

---

## Aider

Aider does not consume Grok `.lsp.json`. Use:

1. Editor-side clangd for the human  
2. Optional: run `scripts/validate-environment.sh` in repo bootstrap docs  
3. Skills as contributor documentation for maintainers  

---

## Mapping profile → host config

| Profile | Memory | Background index | Notes |
|---------|--------|------------------|-------|
| minimal | low | no | CI / toy projects |
| large | medium-high | yes | default |
| ultra | disk PCH | yes | monorepos |

Always keep `--enable-config` so project `.clangd` works across hosts.

---

## Testing a port

1. `./scripts/resolve-clangd.sh`  
2. `./scripts/find-compile-commands.sh`  
3. Host-specific go-to-definition on a known symbol  
4. Confirm no outbound network from plugin scripts (`lsof`/`strace` optional)  

---

## Contributing host adapters

Thin adapters under `docs/examples/` are preferred over forking core.
If you add a first-class host package, keep it in a subfolder and leave
`scripts/` and `config/` shared.
