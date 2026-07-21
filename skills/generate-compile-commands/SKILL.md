---
name: generate-compile-commands
description: >
  Create or refresh compile_commands.json for clangd. Use when C++ go-to-definition
  fails, clangd reports no compile commands, the index is incomplete, the user
  mentions CMAKE_EXPORT_COMPILE_COMMANDS, Bear, compiledb, compile_flags.txt, or
  needs to regenerate the compilation database after build system changes.
---

# generate-compile-commands

clangd quality is dominated by the **compilation database**. Prefer a complete
`compile_commands.json` over `compile_flags.txt`.

## Step 0 — Discover what already exists

```bash
PLUGIN_ROOT="${GROK_PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}"
"$PLUGIN_ROOT/scripts/find-compile-commands.sh" "$PWD"
```

If a database exists, confirm whether it is **stale** (old mtime, zero entries,
wrong build type). Only regenerate when needed.

## nCoderX multi-repo batch (preferred on this machine)

If **ncoderx-dev-infra** is available, use it so GCC 16.1 + vcpkg caches are applied:

```bash
export VCPKG_ROOT="${VCPKG_ROOT:-$HOME/dev/tools/vcpkg}"
~/git/ncoderx-dev-infra/bin/generate-compile-commands-all.sh --list
~/git/ncoderx-dev-infra/bin/generate-compile-commands-all.sh --symlink-only
~/git/ncoderx-dev-infra/bin/generate-compile-commands-all.sh
# or: --only helix-cpp-agent-framework,nexus
```

See `ncoderx-dev-infra/docs/ubuntu-dev.md` § Step 5b.

## CMake (recommended)

### Configure with export

```bash
cmake -S . -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
# or with presets (nCoderX bturn/helix/nexus):
export VCPKG_ROOT="${VCPKG_ROOT:-$HOME/dev/tools/vcpkg}"
export PATH="/opt/gcc-16.1/bin:$PATH"
cmake --preset dev
```

Many projects already set this in `CMakePresets.json` or `CMakeLists.txt`.

### Symlink to project root (best practice)

clangd searches upward from the source file. A root symlink helps:

```bash
ln -sf build/compile_commands.json compile_commands.json
# or:
ln -sf build-debug/compile_commands.json compile_commands.json
```

If the database must stay only under `build/`, either:

- Keep a root symlink, or
- Point clangd with `--compile-commands-dir=build` in project/user `lsp.json`, or
- Set `CompileFlags.CompilationDatabase` in `.clangd` (see `generate-clangd-config.sh`).

### Ninja + CMake

```bash
cmake -S . -B build -G Ninja -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
cmake --build build
```

Ninja does not replace the need for `CMAKE_EXPORT_COMPILE_COMMANDS`.

## Bear (Make / custom compile lines)

When the build is Make-based or opaque:

```bash
# Install bear via package manager when available
bear -- make -j"$(nproc)"
# or:
bear --append -- make
```

Produces `compile_commands.json` in the working directory.

## compiledb (Make)

```bash
pipx run compiledb make
# or: compiledb -n make
```

## Plain Make without helpers

Last resort: maintain `compile_flags.txt` in the project root:

```
-std=c++20
-Iinclude
-Ithird_party/foo/include
-DPROJECT_VERSION=1
```

One flag per line. Sufficient for small projects; **not** ideal for large multi-target trees.

## MSBuild / Visual Studio

- Export compile commands via CMake generators when possible (`Ninja`/`NMake` + export).
- clangd on Windows often works best with a CMake-generated database rather than raw `.vcxproj`.
- If only MSBuild is available, consider `clang-cl` + CMake or third-party exporters; document limitations honestly.

## Exotic / custom build systems

1. Emit a JSON compilation database matching the [Clang format](https://clang.llvm.org/docs/JSONCompilationDatabase.html).
2. Each entry needs `directory`, `file`, and either `command` or `arguments`.
3. Prefer **absolute** paths in `directory` and consistent path style.
4. Place `compile_commands.json` at repo root or symlink there.

## Refresh strategies

| Trigger | Action |
|---------|--------|
| Added/removed targets | Reconfigure + rebuild export |
| Toolchain change | Full reconfigure |
| Only sources changed | Usually no DB refresh needed |
| Switched Debug/Release | Point symlink at the active build dir |

## Common pitfalls

1. **Relative paths** that break when clangd’s CWD differs — prefer absolute `directory` entries (CMake does this).
2. **Generated sources** missing from the DB until their targets are configured.
3. **Multiple databases** (debug vs release) — pick one active symlink; document in README.
4. **vcpkg / superbuilds** — configure the **leaf** project that compiles your code; avoid indexing only the package manager build tree.
5. **Incomplete DB** — zero or few `"file"` entries: configure failed or wrong build dir.
6. **Compile flags only** for a huge monorepo — will not scale; invest in a real database.

## After generating

```bash
"$PLUGIN_ROOT/scripts/find-compile-commands.sh" "$PWD"
"$PLUGIN_ROOT/scripts/validate-environment.sh" --start-dir "$PWD"
```

Optional:

```bash
"$PLUGIN_ROOT/scripts/generate-clangd-config.sh" --profile large --dir "$PWD" --write
```

## Done when

- [ ] `compile_commands.json` validates (non-empty, has `file` entries)
- [ ] Discovery script finds it from project root
- [ ] User knows how to refresh after CMake/toolchain changes
