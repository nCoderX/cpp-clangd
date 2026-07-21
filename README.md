# cpp-agent-lsp

**C++ language intelligence for coding agents** — a local [clangd](https://clangd.llvm.org/)
LSP integration designed for agent workflows (go-to-definition, hover, references,
diagnostics) rather than only interactive IDEs.

| | |
|--|--|
| **Primary host** | [Grok Build](https://x.ai/) (first-class plugin: `.lsp.json`, skills, hooks) |
| **Other hosts** | Portable core works with Claude Code / opencode, Cursor, Continue, Hermes, Pi, Aider, and generic LSP clients — see [Porting](docs/PORTING.md) |
| **Engine** | Local **clangd** only — no cloud language service, no telemetry |

Repository: [https://github.com/nCoderX/cpp-agent-lsp](https://github.com/nCoderX/cpp-agent-lsp)

> **Renamed** from `cpp-clangd` (v1.0.x). Install as `nCoderX/cpp-agent-lsp` and
> enable the plugin name **`cpp-agent-lsp`**.

---

## Why agents need a dedicated C++ LSP package

Coding agents benefit from the same clangd index humans use, but need:

- **Deterministic CLI flags** that start reliably on modern clangd (18+)
- **Offline health checks** (`doctor`, `probe-lsp-args`, SessionStart hooks)
- **compile_commands discovery** for monorepos and multi-repo workspaces
- **Skills / playbooks** agents can follow when setup or diagnosis is required

This repo packages those pieces so agents can navigate large C++ trees without
re-inventing clangd configuration.

---

## Features

- **100% local** — no network calls from scripts, no remote index by default  
- **Zero-to-minimal config** when `compile_commands.json` already exists  
- **Profile system** (`minimal` / `default` / `large` / `ultra`) for monorepos  
- **Multi-repo aware** discovery scripts and agent skills  
- **Self-diagnosing** validation + doctor repair path  

---

## Quick Start (Grok Build — primary host)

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
grok plugin install nCoderX/cpp-agent-lsp --trust

# Or from a local clone
git clone https://github.com/nCoderX/cpp-agent-lsp.git
grok plugin install ./cpp-agent-lsp --trust
```

### 3. Enable plugin + LSP tools

In `~/.grok/config.toml` (merge with your existing lists):

```toml
[plugins]
enabled = ["cpp-agent-lsp"]

[features]
lsp_tools = true
```

If you previously enabled `cpp-clangd`, replace it with `cpp-agent-lsp`.

Restart Grok. The plugin ships `.lsp.json` with the **large** performance profile.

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

## Other coding agents

The **core** is host-agnostic:

| Piece | Role |
|-------|------|
| `config/profiles/*` | clangd CLI profiles |
| `scripts/*` | Offline resolve / find / validate / doctor / probe |
| `skills/*` | Agent playbooks (copy or load as skills) |
| `docs/examples/*` | Claude Code, Cursor, generic LSP client |

Grok-specific packaging lives in `plugin.json`, `.lsp.json`, and `hooks/`.

See **[docs/PORTING.md](docs/PORTING.md)** and examples under `docs/examples/`.

---

## How it works

```text
┌─────────────────────────────────────────────────────────────┐
│ Coding agent (Grok Build primary; others via porting)       │
│  • diagnostics after edits                                  │
│  • optional LSP tool (goToDefinition, hover, …)             │
└───────────────────────────┬─────────────────────────────────┘
                            │ LSP (stdio)
                            ▼
┌─────────────────────────────────────────────────────────────┐
│ clangd (local process)                                      │
│  flags from .lsp.json / host config (large profile default) │
│  + project .clangd  + compile_commands.json                 │
└─────────────────────────────────────────────────────────────┘
```

### Grok LSP merge order (highest first)

1. Project `.grok/lsp.json`  
2. User `~/.grok/lsp.json`  
3. Trusted plugin `.lsp.json`  

Override the plugin defaults without forking.

---

## Profiles and performance tuning

| Profile | When | Highlights |
|---------|------|------------|
| **large** (default) | Most real projects | Background index, memory PCH, result limits 100/200, clang-tidy off |
| **default** | Alias of large | Same as large |
| **ultra** | 1M+ LOC / memory pressure | Tighter limits, **disk** PCH, heavy `.clangd` exclusions |
| **minimal** | Tiny projects / CI agents | No background index, low parallelism |

```bash
ls config/profiles/
cat config/recommended-flags.md
./scripts/generate-clangd-config.sh --profile ultra --print-lsp-args
./scripts/generate-clangd-config.sh --profile ultra --dir . --write
```

Skills: **`optimize-for-large-codebase`**, **`diagnose-cpp-lsp`**.

---

## Multi-repo / monorepo

clangd resolves compile commands **per file** from the nearest database. This package adds:

- `scripts/find-compile-commands.sh` — upward search + common build dirs  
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
| `cpp-agent-lsp` | Router / overview |
| `setup-clangd` | Install/verify clangd + host enablement |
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
| `doctor.sh` | One-shot diagnose + optional host `lsp.json` repair |
| `generate-clangd-config.sh` | Emit `.clangd` / LSP args for a profile |
| `benchmark-index.sh` | Optional local `--check` timing |

---

## Troubleshooting

1. Run `./scripts/doctor.sh --start-dir /path/to/project`  
2. If level is FAIL on **LSP args**, run `doctor.sh --fix-user-lsp` and **restart the agent**  
3. Follow the skill for remaining issues (setup / generate / diagnose / optimize / multi-repo)

### “No LSP servers started successfully”

Usually **bad CLI flags**, not a missing binary:

| Bad flag (clangd 18+) | Fix |
|-----------------------|-----|
| `-j=0` | Omit `-j` or use `-j=N` with N≥1 |
| bare `--function-arg-placeholders` | Use `--function-arg-placeholders=1` |

Confirm with:

```bash
./scripts/probe-lsp-args.sh --profile large
```

---

## Privacy

- Scripts do not call the network.  
- clangd runs as a local process.  
- Optional remote index is **not** enabled by default and should stay self-hosted if used.

---

## License

MIT — see [LICENSE](LICENSE).
