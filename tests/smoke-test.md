# Smoke test — cpp-agent-lsp

Run after install or before release.

## Plugin packaging

```bash
cd /path/to/cpp-agent-lsp
grok plugin validate .
```

Expected: manifest valid; skills + hooks + LSP components discovered.

## Scripts (offline)

```bash
./scripts/resolve-clangd.sh --json "$PWD" || true   # may FAIL if clangd missing
./scripts/find-compile-commands.sh --json /path/to/cpp/project || true
./scripts/probe-lsp-args.sh --profile large         # must OK when clangd installed
./scripts/probe-lsp-args.sh --from-lsp-json .lsp.json
./scripts/validate-environment.sh --start-dir /path/to/cpp/project || true
./scripts/doctor.sh --start-dir /path/to/cpp/project || true
./scripts/generate-clangd-config.sh --profile large --print-lsp-args
./scripts/generate-clangd-config.sh --profile ultra --print-lsp-args
```

Negative checks (must FAIL when clangd ≥ 18):

```bash
./scripts/probe-lsp-args.sh -- -j=0 && exit 1 || true
./scripts/probe-lsp-args.sh -- --function-arg-placeholders && exit 1 || true
```
## Optional live C++ project

```bash
# Example monorepo-style tree with CMake build dir
./scripts/find-compile-commands.sh --json ~/git/helix-cpp-agent-framework
./scripts/validate-environment.sh --start-dir ~/git/helix-cpp-agent-framework
```

## Grok session (manual)

1. `grok plugin install . --trust`  
2. Enable `cpp-agent-lsp` + `lsp_tools`  
3. Open a `.cpp` file with a good compile DB  
4. Use `lsp` tool: hover + goToDefinition on a known symbol  
5. Confirm SessionStart prints `cpp-agent-lsp: OK|WARN|FAIL` once  

## Privacy spot-check

Scripts must not call `curl`, `wget`, or similar. Grep:

```bash
rg -n 'curl|wget|nc |ncat|http://|https://' scripts/ hooks/ || true
```

(Docs may mention URLs; scripts should not fetch.)
