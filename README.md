# cpp-clangd

**High-performance, privacy-first C++ language server plugin** powered by [clangd](https://clangd.llvm.org/).

Primary host: **[Grok Build](https://x.ai/)**.  
Portable core: scripts, profiles, templates, and skills work with other coding agents (Claude Code / opencode, Hermes, Pi, Cursor, Aider, Continue, generic LSP clients).

- **100% local** — no network calls, no telemetry, no cloud language service  
- **Zero-to-minimal config** when `compile_commands.json` already exists  
- **Profile system** (`minimal` / `default` / `large` / `ultra`) tuned for real monorepos  
- **Multi-repo aware** discovery and agent skills  
- **Self-diagnosing** validation scripts and SessionStart health hook  

Repository: [https://github.com/nCoderX/cpp-clangd](https://github.com/nCoderX/cpp-clangd)

---

## Quick Start (Grok Build)

### 1. Install clangd (once per machine)

```bash
# Debian/Ubuntu
sudo apt install clangd

# Fedora
sudo dnf install clang-tools-extra

# macOS
brew install llvm   # ensure clangd is on PATH
```

Prefer **clangd ≥ 18**; **≥ 20** is better for modern C++.

### 2. Install the plugin

```bash
# From GitHub
grok plugin install nCoderX/cpp-clangd --trust

# Or from a local clone
git clone https://github.com/nCoderX/cpp-clangd.git
grok plugin install ./cpp-clangd --trust
```

### 3. Enable plugin + LSP tools

In `~/.grok/config.toml` (merge with your existing lists):

```toml
[plugins]
enabled = ["cpp-clangd"]

[features]
lsp_tools = true
```

Restart Grok. Passive plugin ships `.lsp.json` with the **large** performance profile.

### 4. Open a C++ project with a compile database

```bash
# If you use CMake and lack compile_commands.json:
cmake -S . -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
ln -sf build/compile_commands.json compile_commands.json
```

### 5. Verify

```bash
# From the plugin directory or via GROK_PLUGIN_ROOT after install
./scripts/validate-environment.sh --start-dir /path/to/your/cpp/project
./scripts/probe-lsp-args.sh --from-lsp-json .lsp.json   # must print OK
./scripts/doctor.sh --start-dir /path/to/your/cpp/project
```

If Grok reports **`No LSP servers started successfully`**, run:

```bash
./scripts/doctor.sh --start-dir /path/to/your/cpp/project --fix-user-lsp
# then fully restart the Grok session
```
---

## How it works

```text
┌─────────────────────────────────────────────────────────────┐
│ Grok Build (or other agent)                                 │
│  • Passive diagnostics after edits                                │
│  • optional `lsp` tool (goToDefinition, hover, …)           │
└───────────────────────────┬─────────────────────────────────┘
                            │ LSP (stdio)
                            ▼
┌─────────────────────────────────────────────────────────────┐
│ clangd (local process)                                      │
│  flags from plugin .lsp.json (large profile by default)     │
│  + project .clangd  + compile_commands.json                 │
└─────────────────────────────────────────────────────────────┘
```

| Layer | Location | Host-specific? |
|-------|----------|----------------|
| **Core** | `config/`, `scripts/`, `skills/` | No |
| **Grok integration** | `plugin.json`, `.lsp.json`, `hooks/` | Yes |
| **Porting docs** | `docs/PORTING.md`, `docs/examples/` | Docs only |

Merge priority for Grok LSP servers (highest first):

1. Project `.grok/lsp.json`  
2. User `~/.grok/lsp.json`  
3. Trusted plugin `.lsp.json`  

So you can override the plugin defaults without forking the plugin.

---

## Profiles and performance tuning

| Profile | When | Highlights |
|---------|------|------------|
| **large** (default) | Most real projects | Background index, memory PCH, result limits 100/200, clang-tidy off |
| **default** | Alias of large | Same as large |
| **ultra** | 1M+ LOC / memory pressure | Tighter limits, **disk** PCH, heavy `.clangd` exclusions |
| **minimal** | Tiny projects / CI agents | No background index, low parallelism |

Inspect profiles:

```bash
ls config/profiles/
cat config/recommended-flags.md
./scripts/generate-clangd-config.sh --profile ultra --print-lsp-args
```

Apply ultra for a project (writes higher-priority local LSP config guidance + `.clangd`):

```bash
./scripts/generate-clangd-config.sh --profile ultra --print-lsp-args
# paste into .grok/lsp.json or ~/.grok/lsp.json
./scripts/generate-clangd-config.sh --profile ultra --dir . --write
```

Skills: **`optimize-for-large-codebase`**, **`diagnose-cpp-lsp`**.

---

## Multi-repo / monorepo

clangd resolves compile commands **per file** from the nearest database. This plugin adds:

- `scripts/find-compile-commands.sh` — upward search + common build dirs (`build/`, `cmake-build-*`, `out/`, nested `build/*`, …)
- Skill **`multi-repo-setup`** — monorepo, multi-repo, nested, superbuild patterns

Closest valid `compile_commands.json` wins. Prefer root symlinks for monorepos.

---

## Generating and maintaining `compile_commands.json`

| Build system | Approach |
|--------------|----------|
| CMake | `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON` + symlink to root |
| Ninja (via CMake) | Same export flag |
| Make | `bear -- make` or `compiledb` |
| Tiny projects | `compile_flags.txt` |
| MSBuild | Prefer CMake export when possible |

Full playbook: skill **`generate-compile-commands`**.

### nCoderX hosts (GCC 16.1 + vcpkg)

On machines provisioned with [ncoderx-dev-infra](https://github.com/nCoderX/ncoderx-dev-infra):

```bash
export VCPKG_ROOT="${VCPKG_ROOT:-$HOME/dev/tools/vcpkg}"
~/git/ncoderx-dev-infra/bin/generate-compile-commands-all.sh --list
~/git/ncoderx-dev-infra/bin/generate-compile-commands-all.sh --symlink-only
~/git/ncoderx-dev-infra/bin/generate-compile-commands-all.sh
```

That script sources shared vcpkg/ccache helpers, prefers `/opt/gcc-16.1`, runs
`cmake --preset dev` (or `default`) when needed, and symlinks `compile_commands.json`
to each repo root for clangd.

---

## Skills (agent playbooks)

| Skill | Purpose |
|-------|---------|
| `cpp-clangd` | Router / overview |
| `setup-clangd` | Install/verify clangd + Grok enablement |
| `generate-compile-commands` | Create/refresh compilation database |
| `diagnose-cpp-lsp` | Deep troubleshooting |
| `optimize-for-large-codebase` | ultra profile & exclusions |
| `multi-repo-setup` | Monorepo / multi-root layouts |

---

## Scripts

All scripts are **offline** (`bash`, no network):

| Script | Role |
|--------|------|
| `resolve-clangd.sh` | Find clangd + version |
| `find-compile-commands.sh` | Discover compile DB / flags |
| `validate-environment.sh` | Health report + **LSP args probe** (also SessionStart hook) |
| `probe-lsp-args.sh` | Confirm a flag set answers LSP `initialize` |
| `doctor.sh` | One-shot diagnose + optional `~/.grok/lsp.json` repair |
| `generate-clangd-config.sh` | Emit `.clangd` / LSP args for a profile |
| `benchmark-index.sh` | Optional local `--check` timing |

---

## Troubleshooting

1. Run `./scripts/doctor.sh --start-dir /path/to/project`  
2. If level is FAIL on **LSP args**, run `doctor.sh --fix-user-lsp` and **restart Grok**  
3. Follow the skill suggested by the remaining level (setup / generate / diagnose / optimize / multi-repo)

### “No LSP servers started successfully”

Usually **bad CLI flags**, not a missing binary:

| Bad flag (clangd 18+) | Fix |
|-----------------------|-----|
| `-j=0` | Omit `-j` or use `-j=N` with N≥1 |
| bare `--function-arg-placeholders` | Use `--function-arg-placeholders=1` |

Shipped **1.0.1+** profiles are fixed. Confirm with:

```bash
./scripts/probe-lsp-args.sh --profile large
``` 
3. Read [docs/GROK-BUILD-LIMITATIONS.md](docs/GROK-BUILD-LIMITATIONS.md) for client-side gaps  
4. Confirm `lsp_tools` and plugin trust/enable  

Common fixes:

- **No clangd** → install + PATH / absolute `command` override  
- **No compile commands** → CMake export + symlink  
- **Slow / huge** → ultra profile + `.clangd` exclusions  
- **Wrong includes** → regenerate DB with the real toolchain; `--query-driver` for cross compilers  

---

## Privacy & Security

- clangd runs as a **local** process on your machine.  
- Plugin scripts and hooks perform **no network I/O**.  
- No analytics, no crash phone-home, no remote model for indexing.  
- Optional clangd **remote-index** is **not** enabled by default; if you use it, you can self-host and keep data on your network (see clangd docs).  
- Hooks only print a local health line on `SessionStart` (fail-open).  

---

## Porting Guide

See **[docs/PORTING.md](docs/PORTING.md)** and **[docs/examples/](docs/examples/)** for:

- Claude Code / opencode  
- Hermes, Pi  
- Cursor, Continue, Aider  
- Generic LSP clients  

**Core** (reuse as-is): `config/`, `scripts/`, `skills/`.  
**Grok-only**: `plugin.json`, `.lsp.json`, `hooks/`.

---

## Version compatibility

| Component | Recommendation |
|-----------|----------------|
| clangd | ≥ 18 required for best results; **≥ 20 preferred** |
| Grok Build | Plugin API with `.lsp.json` support (current alpha/docs) |
| C++ language | C++11–C++26 as supported by your clangd + compile DB |

---

## Success checklist

- [ ] `clangd --version` ≥ 18  
- [ ] Plugin installed with `--trust` and listed under `[plugins].enabled`  
- [ ] `[features] lsp_tools = true` when active LSP queries are needed  
- [ ] Valid `compile_commands.json` (or intentional `compile_flags.txt`)  
- [ ] `validate-environment.sh` is not `FAIL`  
- [ ] Hover / go-to-definition work on a known symbol after index warm-up  
- [ ] Multi-root projects each have a discoverable database  

---

## Contributing / Extending

1. Keep **core** host-agnostic (no Grok-only assumptions in scripts).  
2. Document any new Grok-only fields only after **empirical probe** (see `tests/probe-lsp-schema.md`).  
3. Run:

   ```bash
   grok plugin validate .
   ./scripts/validate-environment.sh --start-dir /path/to/cpp/project
   ```

4. Bump `version` in `plugin.json` and `.grok-plugin/plugin.json`, update `CHANGELOG.md`.  

License: **MIT** (see [LICENSE](LICENSE)).

---

## Project layout

```text
cpp-clangd/
├── plugin.json / .grok-plugin/plugin.json
├── .lsp.json                 # Grok LSP: large profile
├── skills/                   # Agent skills
├── config/profiles/          # minimal | default | large | ultra
├── scripts/                  # Discovery & validation
├── hooks/hooks.json          # SessionStart health
├── docs/                     # Porting + limitations
└── tests/                    # Checklists & probes
```
