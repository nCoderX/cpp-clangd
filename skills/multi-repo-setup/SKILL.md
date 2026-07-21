---
name: multi-repo-setup
description: >
  Configure clangd for monorepos, multi-repo workspaces, nested C++ projects,
  and shared compile_commands strategies. Use when multiple repositories are
  open, nested CMake projects confuse the index, go-to-definition jumps to the
  wrong project, or the user mentions multi-root, multi-repo, or monorepo C++.
---

# multi-repo-setup

## Concepts

| Layout | Description | clangd approach |
|--------|-------------|-----------------|
| **True monorepo** | One VCS root, many packages | One or few compile DBs; careful `CompilationDatabase` / symlinks |
| **Multi-repo workspace** | Several independent checkouts | Each root needs its own DB; avoid cross-wiring |
| **Nested projects** | Subdirs with own CMake | Prefer closest DB; optional per-subtree `.clangd` |
| **Superbuild** | Outer CMake builds inner | Index the **inner** projects that own sources |

Client-side multi-root markers (e.g. undocumented `rootMarkers`) may not exist
in Grok Build — see `docs/GROK-BUILD-LIMITATIONS.md`. Rely on **clangd + layout**.

## Step 1 — Inventory roots

For each candidate root:

```bash
PLUGIN_ROOT="${GROK_PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}"
"$PLUGIN_ROOT/scripts/find-compile-commands.sh" --json /path/to/root
```

Record path of `compile_commands.json` / `compile_flags.txt` and entry counts.

## Step 2 — Patterns that work

### A. Monorepo with single top-level database

```text
repo/
  compile_commands.json -> build/compile_commands.json
  package-a/
  package-b/
  build/
```

Simplest for clangd. Ensure the top-level CMake exports **all** packages you care about.

### B. Monorepo with per-package databases

```text
repo/
  package-a/
    compile_commands.json -> build/compile_commands.json
    .clangd
  package-b/
    compile_commands.json -> build/compile_commands.json
    .clangd
```

Closest DB wins when editing files under each package. Add package-level `.clangd`
if needed:

```yaml
CompileFlags:
  CompilationDatabase: build
```

### C. Multi-repo workspace (siblings)

```text
workspace/
  libfoo/   # own git + own compile_commands.json
  appbar/   # own git + own compile_commands.json
```

- Do not symlink appbar to libfoo’s database.
- Open the folder that matches the code you edit (or ensure each has a DB).
- Cross-repo navigation only works if include paths in the **active** DB point
  at the other repo (e.g. installed prefix or source path in CMake).

### D. Nested third-party checkouts

Exclude from indexing via `.clangd` PathMatch (template already has patterns).
Your app’s DB should still contain the flags that **use** those headers.

## Step 3 — Shared compile_commands strategies

| Strategy | Pros | Cons |
|----------|------|------|
| Root symlink to one build dir | Simple | One config only (Debug vs Release) |
| `CompilationDatabase` in `.clangd` | Explicit | Must maintain path |
| `--compile-commands-dir` in lsp.json | Client-level | Grok project/user override; one dir per server instance |
| Merge DBs (custom tooling) | Unified | Fragile; avoid unless you own the merger |

## Step 4 — Grok multi-folder notes

- Plugin registers **one** clangd server config globally for enabled workspaces.
- clangd still resolves per-file compile commands from the nearest database.
- Project `.grok/lsp.json` can pin `--compile-commands-dir` when a workspace
  always uses a fixed layout.
- Subagents reuse parent LSP runtime — keep the parent workspace correct.

## Step 5 — Validation

From each active root:

```bash
"$PLUGIN_ROOT/scripts/validate-environment.sh" --start-dir /path/to/root
```

Manually test:

1. Go-to-definition **within** a package  
2. Go-to-definition into a **sibling** package (only if CMake includes allow it)  
3. No accidental jumps into unrelated build trees  

## Done when

- [ ] Every actively edited root has a discoverable compile database
- [ ] Nested projects do not steal the wrong DB (closest-wins verified)
- [ ] Third-party trees excluded from indexing where appropriate
- [ ] User knows which profile (large vs ultra) fits the combined size
