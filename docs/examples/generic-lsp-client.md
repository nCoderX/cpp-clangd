# Example: Generic LSP client

Use the **large** profile args with any client that can spawn a language server
over stdio.

## Minimal

```json
{
  "clangd": {
    "command": "clangd",
    "args": [
      "--background-index",
      "--clang-tidy=0",
      "--header-insertion=never",
      "--completion-style=detailed",
      "--function-arg-placeholders",
      "--limit-results=100",
      "--limit-references=200",
      "--pch-storage=memory",
      "--ranking-model=decision_forest",
      "-j=0",
      "--log=error",
      "--enable-config"
    ]
  }
}
```

## Project files

```bash
# From cpp-clangd checkout
./scripts/generate-clangd-config.sh --profile large --dir /path/to/project --write
# Ensure compile_commands.json exists at project root or under build/
```

## Health

```bash
./scripts/validate-environment.sh --start-dir /path/to/project
```
