---
name: optimize-for-large-codebase
description: >
  Tune clangd for large C++ monorepos and heavy template codebases. Use when
  indexing is slow, memory is high, first query is delayed, validate-environment
  suggests the ultra profile, or the user mentions large codebase performance,
  PCH storage, background index, or excluding third_party from clangd.
---

# optimize-for-large-codebase

Default plugin profile is **large**. Move to **ultra** when the tree is extreme.

## Step 1 — Measure rough size

```bash
PLUGIN_ROOT="${GROK_PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}"
"$PLUGIN_ROOT/scripts/find-compile-commands.sh" --json "$PWD"
"$PLUGIN_ROOT/scripts/validate-environment.sh" --start-dir "$PWD"
```

Heuristics:

| Signal | Suggestion |
|--------|------------|
| entries ≈ ≥ 8000 | ultra profile |
| RSS / swap thrash during index | `--pch-storage=disk`, add explicit `-j=N` (N≥1; never 0) |
| Heavy `third_party/` noise | `.clangd` PathMatch exclusions |
| Small project, agent in CI | minimal profile |

## Step 2 — Switch CLI profile (Grok)

Grok has **no runtime profile switch** in the plugin API. Override via
**project** or **user** `lsp.json` (higher priority than the plugin):

```bash
"$PLUGIN_ROOT/scripts/generate-clangd-config.sh" --profile ultra --print-lsp-args
```

Write the printed JSON to:

- `<repo>/.grok/lsp.json` (team-shared), or
- `~/.grok/lsp.json` (personal default)

Restart the Grok session after changing LSP config.

### ultra args (reference)

```
--background-index
--clang-tidy=0
--header-insertion=never
--completion-style=detailed
--function-arg-placeholders=1
--limit-results=50
--limit-references=100
--pch-storage=disk
--ranking-model=decision_forest
--log=error
--pretty
--enable-config
```

Optional under memory pressure: add `-j=2` (or similar). **Never** `-j=0`.

## Step 3 — Project `.clangd` exclusions

```bash
"$PLUGIN_ROOT/scripts/generate-clangd-config.sh" --profile ultra --dir "$PWD" --write
```

Ensure exclusions cover (adjust names):

- `third_party/`, `external/`, `vendor/`
- `build/`, `out/`, `cmake-build-*`
- `vcpkg/`, `vcpkg_installed/`, `_deps/`
- `.cache/`

Do **not** exclude primary `src/` / `include/` / `lib/` trees.

## Step 4 — Memory vs disk PCH

| Mode | Flag | Trade-off |
|------|------|-----------|
| memory | `--pch-storage=memory` | Faster, higher peak RSS (large default) |
| disk | `--pch-storage=disk` | Lower peak RSS, more I/O (ultra default) |

## Step 5 — Background indexing strategies

- Keep `--background-index` for multi-file navigation.
- Use `Index.Background: Skip` only for path matches you truly want ignored, or for **minimal** profile globally.
- Avoid opening unrelated huge workspaces in the same session when RAM is tight.

## Step 6 — Generated code & third-party

- Prefer not listing generated-only directories as workspace roots.
- If generated sources must be indexed, ensure they appear in `compile_commands.json` with correct `-I` flags.
- Vendored code: exclude from index; rely on the DB for the rare TU that compiles against it.

## Step 7 — Verify

```bash
"$PLUGIN_ROOT/scripts/validate-environment.sh" --start-dir "$PWD"
# optional:
"$PLUGIN_ROOT/scripts/benchmark-index.sh" --file path/to/hot/file.cpp
```

## Done when

- [ ] Profile args applied via project/user `lsp.json` if not using plugin default
- [ ] `.clangd` exclusions in place
- [ ] Interactive queries usable after warm-up
- [ ] User understands how to revert to large/minimal
