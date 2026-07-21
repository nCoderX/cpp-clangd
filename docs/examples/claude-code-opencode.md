# Example: Claude Code / opencode

## Skills

Copy or symlink:

```bash
# Project scope example
mkdir -p .claude/skills
cp -a /path/to/cpp-agent-lsp/skills/* .claude/skills/
```

Or install this repository as a Claude-compatible plugin if your host discovers
`skills/` + plugin manifests automatically.

## Environment variable for scripts

Skills reference:

```bash
PLUGIN_ROOT="${GROK_PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-/path/to/cpp-agent-lsp}}"
```

When not loaded as a Grok/Claude plugin, set:

```bash
export CLAUDE_PLUGIN_ROOT=/path/to/cpp-agent-lsp
```

## LSP

If the host accepts Grok-style `.lsp.json`, point it at this repo’s file.
Otherwise paste args from:

```bash
./scripts/generate-clangd-config.sh --profile large --print-lsp-args
```

into the host’s language server settings.

## Hooks

Optional: translate `hooks/hooks.json` SessionStart into the host’s hook format
to run `scripts/validate-environment.sh --hook`.
