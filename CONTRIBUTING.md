# Contributing

cedar.nvim is a small Lua plugin that connects Neovim to Cedar's own language server.
Bug reports and fixes are welcome.
For anything larger than a bug fix, open an issue first to agree on the design.

## What belongs here

The plugin covers what Neovim needs and the language server can't provide: filetypes, highlighting, choosing a schema, commands, how errors are shown, and formatting `.cedarschema` files, which Cedar has no formatter for.
Parsing, validation, completion, and policy formatting belong in [cedar-language-server](https://github.com/cedar-policy/cedar/tree/main/cedar-language-server), and a bug in one of those should be reported there.
An error that `cedar validate` also reports comes from Cedar, not from this plugin.

## Build and test

Nothing needs building.
The tests need Neovim 0.12 and `cedar-language-server` on `$PATH`, which the [README](README.md#install) shows how to install.

```sh
git clone https://github.com/micahhausler/cedar.nvim
cd cedar.nvim
nvim --clean --headless -l tests/run.lua
```

The command prints a line per check and exits with an error if any fail.

This opens a file with the checkout's code and none of your own config:

```sh
nvim --clean --cmd 'set rtp^=.' --cmd "lua vim.g.cedar = { inline_errors = true } vim.lsp.enable('cedar')" tests/fixtures/one/policies/bad.cedar
```

The `--clean` flag matters when the plugin is also installed, because the installed copy's `lsp/cedar.lua` overrides the checkout's.

## Layout

- `plugin/cedar.lua` registers filetypes and commands.
- `lsp/cedar.lua` is the language server config that `vim.lsp.enable('cedar')` loads.
- `lua/cedar.lua` holds the logic behind the commands and options.
- `lua/cedar/schema_format.lua` formats `.cedarschema` text and uses nothing else from the plugin.
- `syntax/` and `ftplugin/` hold highlighting and comment settings for `cedar` and `cedarschema` files.
- `tests/run.lua` runs every check against a real server and the files in `tests/fixtures/`.

## Conventions

- **No plugin dependencies.** The plugin uses only Neovim's built-in API.
- **New behavior is off by default.** Anything that draws on the screen or edits a file on its own is an option in `vim.g.cedar`.
- **No default key mappings.** Commands and Neovim's own LSP keys cover everything, and people map what they want.
- **Highlighting works without the server.** Files in `syntax/` never depend on the language server.
- **Colors come from the color scheme.** Highlight groups link to standard groups with `hi def link`.

## Fixtures

Each directory in `tests/fixtures/`, apart from `format/`, is one schema with policies that use it.
`format/` holds `messy.cedarschema` and `formatted.cedarschema`, the text `:CedarFormat` turns it into.
The tests open every file in `k8s/policies/` and `photos/policies/` and expect no errors, so a new valid policy needs no test code.
A file in an `invalid/` directory needs an entry in `tests/run.lua` with part of the error it should produce.
The CLI confirms what Cedar itself says about a fixture:

```sh
cedar validate --schema tests/fixtures/k8s/k8s.cedarschema --policies tests/fixtures/k8s/policies/guardrails.cedar
```

Fixtures use made-up names such as `alice`, never real users, accounts, or policies.

## Pull requests

Each pull request is one commit with a message that says what changed for the user.
A change to a command or option updates the README in the same commit.
Markdown files put one sentence per line.

Contributions are licensed under [Apache 2.0](LICENSE).
