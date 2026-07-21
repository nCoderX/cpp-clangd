# Example: Cursor / Continue

## clangd binary

Install clangd and ensure the editor’s C/C++ extension uses it (Cursor often
uses the LLVM clangd extension or a bundled path).

## Flags

Mirror **large** profile flags from `config/profiles/large.json` in the
extension settings (args array). Prefer:

- `--header-insertion=never` for agent-friendly edits  
- `--clang-tidy=0` unless you explicitly want tidy cost  
- `--enable-config` so project `.clangd` applies  

## compile_commands.json

Unchanged: CMake export + symlink to project root.

## Agent skills (optional)

If using Cursor skills:

```bash
mkdir -p .cursor/skills
cp -a /path/to/cpp-agent-lsp/skills/* .cursor/skills/
```

## Continue

Add a custom context/provider or docs snippet pointing maintainers at
`scripts/validate-environment.sh` and the generate-compile-commands skill.
Continue does not load Grok `.lsp.json`; rely on the editor LSP + portable core.
