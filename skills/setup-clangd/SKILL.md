---
name: setup-clangd
description: >
  Install, locate, and verify clangd for the cpp-agent-lsp plugin. Use when clangd
  is missing, version is too old, C++ LSP will not start, the user asks to set
  up clangd / C++ language server / cpp-agent-lsp, or validate-environment reports
  FAIL for clangd. Covers PATH discovery, install options, compile database
  presence, optional .clangd generation, and Grok lsp_tools enablement.
---

# setup-clangd

Make the environment ready for production C++ intelligence via clangd.

## Step 1 — Resolve plugin scripts

```bash
PLUGIN_ROOT="${GROK_PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}"
SCRIPTS="${PLUGIN_ROOT}/scripts"
# Fallback: path to the installed/cloned cpp-agent-lsp repo
```

## Step 2 — Detect clangd

```bash
"$SCRIPTS/resolve-clangd.sh" "$PWD"
"$SCRIPTS/resolve-clangd.sh" --json --min-version 18 "$PWD"
```

Record:

- Absolute path
- Major version (want **≥ 18**, prefer **≥ 20**)

If `CLANGD_PATH` is set, it takes priority. Project-local binaries under
`.tools/clangd`, `tools/clangd`, or `bin/clangd` are preferred over system PATH.

## Step 3 — Install if missing (guidance only; no network from scripts)

Pick the platform. **Do not** pipe remote scripts blindly; show the user options:

| Platform | Suggested command |
|----------|-------------------|
| Debian/Ubuntu | `sudo apt install clangd` or LLVM apt packages from apt.llvm.org |
| Fedora | `sudo dnf install clang-tools-extra` |
| Arch | `sudo pacman -S clang` |
| macOS Homebrew | `brew install llvm` then ensure `clangd` is on `PATH` |
| Manual | Download **clangd** from LLVM GitHub releases; place on `PATH` or set `CLANGD_PATH` |

Re-run `resolve-clangd.sh` after install.

### If binary is outside PATH

Grok `.lsp.json` uses `"command": "clangd"`. For a non-PATH binary, create a
**project** or **user** override that wins over the plugin:

`~/.grok/lsp.json` or `<repo>/.grok/lsp.json`:

```json
{
  "clangd": {
    "command": "/absolute/path/to/clangd",
    "args": ["--background-index", "--clang-tidy=0", "--header-insertion=never",
             "--completion-style=detailed", "--function-arg-placeholders=1",
             "--limit-results=100", "--limit-references=200",
             "--pch-storage=memory", "--ranking-model=decision_forest",
             "--log=error", "--pretty", "--enable-config"],
    "extensionToLanguage": {
      ".c": "c", ".h": "c", ".cc": "cpp", ".cpp": "cpp", ".cxx": "cpp",
      ".hh": "cpp", ".hpp": "cpp", ".hxx": "cpp"
    },
    "startupTimeout": 60000,
    "restartOnCrash": true,
    "maxRestarts": 3
  }
}
```

Or generate args with:

```bash
"$SCRIPTS/generate-clangd-config.sh" --profile large --print-lsp-args
```

## Step 4 — Compile database

```bash
"$SCRIPTS/find-compile-commands.sh" "$PWD"
```

- If missing → run **generate-compile-commands** skill.
- If present → note path and approximate entry count.

## Step 5 — Optional project `.clangd`

```bash
"$SCRIPTS/generate-clangd-config.sh" --profile large --dir "$PWD" --write
```

Use `--force` only if overwriting is intentional.

## Step 6 — Grok Build integration checklist

Confirm with the user (do not silently edit global config unless asked):

1. **Install + trust**

   ```bash
   grok plugin install nCoderX/cpp-agent-lsp --trust
   # or local: grok plugin install /path/to/cpp-agent-lsp --trust
   ```

2. **Enable plugin** in `~/.grok/config.toml`:

   ```toml
   [plugins]
   enabled = ["cpp-agent-lsp"]  # merge with existing list
   ```

3. **Enable LSP tools** (for active queries: goToDefinition, hover, …):

   ```toml
   [features]
   lsp_tools = true
   ```

   Or one-shot: `GROK_LSP_TOOLS=1 grok`

4. **Trust** project folder if project-local LSP/hooks apply (`/hooks-trust` or `--trust` as documented).

5. Restart the Grok session so plugin LSP is picked up.

## Step 7 — Report environment health

```bash
"$SCRIPTS/validate-environment.sh" --start-dir "$PWD"
"$SCRIPTS/probe-lsp-args.sh" --from-lsp-json "${PLUGIN_ROOT}/.lsp.json"
# One-shot guided repair (optional):
"$SCRIPTS/doctor.sh" --start-dir "$PWD" --fix-user-lsp
```

Present a clear summary:

- clangd path + version
- compile database path + entry estimate
- whether LSP args probe passes (must initialize)
- whether ultra profile is suggested
- remaining actions

## Done when

- [ ] clangd resolves and is ≥ 18
- [ ] compile DB exists or user consciously uses `compile_flags.txt`
- [ ] Plugin trusted + enabled (Grok)
- [ ] `lsp_tools` enabled if active LSP tool is required
- [ ] `probe-lsp-args` / validate-environment is not FAIL
- [ ] Session restarted after LSP config changes
