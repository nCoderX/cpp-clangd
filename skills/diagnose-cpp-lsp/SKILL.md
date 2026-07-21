---
name: diagnose-cpp-lsp
description: >
  Deep troubleshooting for C++ clangd / LSP problems: missing index, no compile
  commands, wrong includes, slow queries, multi-root issues, version skew,
  bad completions, header insertion. Use when go-to-definition fails, hover is
  empty, diagnostics are wrong, clangd crashes, or performance is poor after
  setup-clangd.
---

# diagnose-cpp-lsp

Systematic playbook. Prefer evidence over guesswork.

## 0. Baseline

```bash
PLUGIN_ROOT="${GROK_PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}"
SCRIPTS="${PLUGIN_ROOT}/scripts"

"$SCRIPTS/validate-environment.sh" --start-dir "$PWD"
"$SCRIPTS/resolve-clangd.sh" --json "$PWD"
"$SCRIPTS/find-compile-commands.sh" --json "$PWD"
```

Also confirm Grok-side:

- Plugin **enabled** and **trusted**
- `[features] lsp_tools = true` if using the active `lsp` tool
- No conflicting project/user `lsp.json` pointing at a broken command
- Session restarted after install

---

## Symptom A — “No compile commands” / empty diagnostics

**Checks**

1. `find-compile-commands.sh` fails → create DB (**generate-compile-commands**).
2. DB exists only under `build/` without symlink → add root symlink or
   `CompilationDatabase` / `--compile-commands-dir`.
3. DB is empty (0 entries) → CMake configure did not export; reconfigure with
   `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON`.
4. File not in the database (new target) → reconfigure / rebuild export.

**Fix pattern**

```bash
cmake -S . -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
ln -sfr build/compile_commands.json compile_commands.json   # GNU ln
```

---

## Symptom B — Wrong include paths / system headers / red squiggles everywhere

**Causes**

- Database built with a different compiler/sysroot than the code expects
- Cross toolchain without `--query-driver`
- Stale DB after toolchain upgrade
- Editing a header not covered by any TU in the DB

**Fixes**

1. Regenerate `compile_commands.json` with the real toolchain.
2. For cross compilers, user/project lsp override:

   ```text
   --query-driver=/path/to/*-g++
   ```

3. Ensure the open `.cpp` is a file that actually compiles in the build.
4. Check `.clangd` `CompileFlags.Add/Remove` for accidental damage.

---

## Symptom C — Missing or incomplete index / find-references empty

**Causes**

- Background index still cold (wait; large projects take minutes)
- `--background-index` disabled (minimal profile)
- Path excluded via `.clangd` `If` / `PathMatch`
- Index cache corrupt (rare)

**Fixes**

1. Confirm large/ultra profile includes `--background-index`.
2. Wait / re-open file after index builds (`.cache/clangd` may appear).
3. Review `.clangd` exclusions — do not exclude your own `src/`.
4. Optional: remove project `.cache/clangd` and restart (local only).

---

## Symptom D — Slow first query / high memory / CPU pegged

**Actions**

1. Run **optimize-for-large-codebase** (ultra profile, disk PCH, exclusions).
2. Disable clang-tidy (default already `--clang-tidy=0`).
3. Reduce `-j` if the machine is small (override args).
4. Exclude `third_party/`, `vcpkg/`, `build/` via `.clangd` template.
5. Confirm not indexing multiple huge build trees at once.

```bash
"$SCRIPTS/generate-clangd-config.sh" --profile ultra --print-lsp-args
"$SCRIPTS/generate-clangd-config.sh" --profile ultra --dir "$PWD" --write
```

---

## Symptom E — Multi-root / multi-repo confusion

See **multi-repo-setup**. Quick checks:

- Each root has its own `compile_commands.json` or shared monorepo DB
- No single wrong DB “winning” for nested projects
- Grok workspace folder matches the tree you intend

---

## Symptom F — Version skew (clangd vs project compiler)

- clangd 14–17 may mishandle C++20/23 constructs used with GCC 14+/Clang 19+.
- Prefer clangd **≥ 20** for modern codebases.
- Diagnostics may differ from the project’s compiler — that is normal; severity varies.

```bash
"$SCRIPTS/resolve-clangd.sh" --min-version 18 "$PWD"
```

---

## Symptom G — Completion quality / unwanted header insertion

Defaults use:

- `--header-insertion=never`
- `--completion-style=detailed`
- `--limit-results=100`

If a user override re-enabled header insertion, restore `never` for agent workflows.

---

## Symptom H — clangd will not start in Grok

Error often looks like: **`No LSP servers started successfully`**.

1. `command -v clangd` fails → **setup-clangd**.
2. **Probe flags against local clangd** (most common after clangd upgrades):

   ```bash
   "$SCRIPTS/probe-lsp-args.sh" --from-lsp-json "$PLUGIN_ROOT/.lsp.json"
   "$SCRIPTS/probe-lsp-args.sh" --from-lsp-json ~/.grok/lsp.json   # if present
   ```

   Fatal examples on clangd 18+:
   - `-j=0` → worker threads cannot be 0
   - bare `--function-arg-placeholders` → requires `=0` or `=1`

   Quick repair:

   ```bash
   "$SCRIPTS/doctor.sh" --start-dir "$PWD" --fix-user-lsp
   # then restart the Grok session
   ```

3. Absolute path needed → project/user `lsp.json` with absolute `command`.
4. Plugin not trusted → install with `--trust`.
5. Plugin disabled → add to `[plugins].enabled`.
6. Conflicting empty/broken project `lsp.json` → fix or remove.
7. Check Grok logs for `LspServerFailed` / startup timeout — increase
   `startupTimeout` in override if needed (plugin default 60000).

---

## Optional local check

```bash
"$SCRIPTS/benchmark-index.sh" --file path/to/some.cpp "$PWD"
"$SCRIPTS/doctor.sh" --start-dir "$PWD"
```

## Escalation order

1. `doctor.sh` / validate-environment + **probe-lsp-args**  
2. fix compile database  
3. fix clangd version/path  
4. tune profile / `.clangd`  
5. multi-repo layout  
6. document residual Grok client limits (`docs/GROK-BUILD-LIMITATIONS.md`)
