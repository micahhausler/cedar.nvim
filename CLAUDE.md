# cedar.nvim

A Lua plugin that connects Neovim to `cedar-language-server`, plus Vim syntax files.
`README.md` covers usage, and `CONTRIBUTING.md` covers layout, conventions, and fixtures.

## Checks

Run this before saying a change is done:

```sh
nvim --clean --headless -l tests/run.lua
```

It prints to stderr and needs `cedar-language-server` on `$PATH`.
A change to `syntax/`, a command, or an option comes with a check in `tests/run.lua`.

## Nothing personal

Never add names, handles, emails, hostnames, account IDs, or real policies, in fixtures or anywhere else.

## Language server behavior

These were checked against Cedar v4.16.0, the tag in the README's install command.
Recheck them when the tag changes.

- The server handles messages concurrently. An association sent right after `didOpen` can be dropped, so `associate` in `lua/cedar.lua` confirms it through the code lens and retries.
- The server picks a file's kind from its extension: `.cedar`, `.cedarschema`, `.cedarschema.json`, or `.cedarentities.json`.
- The server never looks for a schema. The plugin finds one and sends `cedar.associateSchema`.
- The server writes `./logs` into its working directory, so `lsp/cedar.lua` starts it in Neovim's state directory.
- It advertises rename but doesn't implement it.
- It formats policies only, and returns nothing for a policy with a syntax error.
- Its policy formatter indents by four spaces whatever the client asks for. Schemas are formatted by `lua/cedar/schema_format.lua`, which follows `cedar-policy-core/src/validator/cedar_schema/grammar.lalrpop` and indents by two, as Cedar's schema printer does.
- It offers fixes only for misspelled entity types and action names. Those diagnostics carry `data`, which is how the `gra` tip decides to appear.
- Errors name a policy by its position (`policy0`), even when it has an `@id`.

## Neovim behavior

- `lsp/cedar.lua` lists the `json` filetype, and `root_dir` skips other JSON files by not calling `on_dir`.
- In syntax files, later matches win at the same position and `syn keyword` beats both. Cedar's words depend on context (`resource.action`, `type:`), so they are matches, ordered from general to specific.
- Built-in virtual lines use one color per line and don't wrap, so `inline_errors` draws its own.
- A statusline expression runs for every window, so `tip` returns an empty string outside the active one.
