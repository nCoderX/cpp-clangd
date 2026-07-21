# Grok Build Limitations & Enhancement Requests

Grok Build is the **primary host** for cpp-agent-lsp. This document records
**empirically tested** behavior of Grok’s plugin LSP integration. Other hosts
should treat this as Grok-specific; portable setup lives in `scripts/` and
`docs/PORTING.md`. It avoids shipping unverified config keys.

Policy: **test → document → ship only proven fields**.

Related probe procedure: [`tests/probe-lsp-schema.md`](../tests/probe-lsp-schema.md).

---

## Documented LSP server fields (baseline)

Per Grok documentation (`README` / `05-configuration.md`), each server entry supports:

| Field | Status |
|-------|--------|
| `command` | Documented, required |
| `extensionToLanguage` | Documented, required |
| `args` | Documented |
| `transport` | Documented (`stdio` / `socket`) |
| `env` | Documented |
| `initializationOptions` | Documented |
| `settings` | Documented |
| `workspaceFolder` | Documented |
| `startupTimeout` | Documented |
| `shutdownTimeout` | Documented |
| `restartOnCrash` | Documented |
| `maxRestarts` | Documented |

**Shipped `.lsp.json` uses only these fields.**

---

## Probe results

Probes run during plugin development (Grok CLI `plugin validate` + schema review).
Update this table when re-probed on new Grok versions.

**Environment:** Grok `0.2.108` (`~/.grok/version.json`), date **2026-07-21**.

| Candidate field / capability | How tested | Result | Shipped? |
|------------------------------|------------|--------|----------|
| Documented fields only in `.lsp.json` | `grok plugin validate` on plugin root | **PASS** — components: skills, hooks, **LSP servers** | Yes |
| `rootMarkers` array on server entry | Temporary inject into `.lsp.json` + `grok plugin validate` | **Validate still PASS** — validator is manifest-centric and does not reject unknown LSP keys. Field is **not documented** in Grok LSP schema. No runtime proof it selects roots. Restored clean `.lsp.json` without `rootMarkers`. | **No** |
| Multi-candidate `command` / fallback binaries | Schema docs + binary review | Only single `command` string documented | No — use `resolve-clangd.sh` + user override |
| Runtime profile selection API | Docs review | Not available; override via project/user `lsp.json` | N/A |
| Plugin enablement | Live `config.toml` | Plugins disabled by default unless listed in `[plugins].enabled` | Documented in README |
| Offline scripts | `resolve` / `find` / `validate` on sample C++ trees | Works; FAIL correctly when clangd missing; finds nested `build/dev/compile_commands.json` | Yes |

### Interpretation of `rootMarkers`

- Other editors (e.g. some Neovim/coc.nvim configs) use client-side root markers.  
- Grok’s published schema **does not list** `rootMarkers`.  
- `grok plugin validate` focuses on **plugin manifest** validity, not full LSP JSON schema enforcement — a validate PASS with extra keys is **not** proof of runtime support.  
- Therefore **cpp-agent-lsp does not ship `rootMarkers`**.  
- Root discovery is handled by **clangd** (`compile_commands.json`, `compile_flags.txt`, `.clangd`) plus our **find-compile-commands** scripts and multi-repo skills.

---

## Workarounds we ship

| Gap | Workaround |
|-----|------------|
| No client rootMarkers | clangd-side discovery + `find-compile-commands.sh` + multi-repo skill |
| No multi-path command | `resolve-clangd.sh`; absolute `command` in project/user `lsp.json` |
| No profile switch API | `generate-clangd-config.sh --print-lsp-args` → write override `lsp.json` |
| lsp tool hidden by default | Document `[features] lsp_tools = true` |
| Plugin disabled by default | Document `[plugins].enabled` |

---

## Enhancement requests (for Grok Build team)

These would materially improve C++ / multi-root agent workflows. Suitable for a
feature request or discussion with the Grok Build team when you choose to file one.

### 1. Official `rootMarkers` (or equivalent)

**Problem:** Multi-root and monorepo C++ workspaces need predictable project root
selection when several markers exist (nested CMake, multiple packages).

**Proposal:** Document and implement optional `rootMarkers: string[]` on LSP server
entries (priority-ordered), or a first-class multi-root policy.

**Why:** Aligns with other LSP clients; reduces wrong compile DB selection.

### 2. Documented multi-candidate command resolution

**Problem:** clangd may live in versioned paths (`/usr/lib/llvm-20/bin/clangd`)
without being first on `PATH`.

**Proposal:** Support `command` as string **or** ordered list, or `commandCandidates[]`,
with clear precedence; document absolute-path recommendations.

### 3. Strict LSP config schema validation

**Problem:** Unknown keys may be ignored silently; plugins can ship dead config.

**Proposal:** `grok plugin validate` warns on unknown LSP keys; document
fail-open vs fail-closed policy.

### 4. Plugin-level profile / settings overlays

**Problem:** Switching large → ultra requires users to write override `lsp.json`.

**Proposal:** Optional plugin metadata for named arg profiles selectable via config.

### 5. Publish root / multi-folder LSP behavior

**Problem:** Agents need certainty about workspace folders sent to servers when
multiple directories are open.

**Proposal:** Document initialization `workspaceFolders` behavior and whether
per-folder server instances are ever used.

---

## How to re-run probes

```bash
# From a clone of this repo
./tests/run-probes.sh   # if present
# or follow tests/probe-lsp-schema.md manually
grok plugin validate .
```

Record Grok version:

```bash
grok --version 2>/dev/null || cat ~/.grok/version.json
```

Update the probe results table with date, Grok version, and outcome.
