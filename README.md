# cedar.nvim

Neovim support for [Cedar](https://www.cedarpolicy.com/) policies and schemas: highlighting, plus diagnostics, hover, completion, go to definition, symbols, folding, and formatting from Cedar's own [language server](https://github.com/cedar-policy/cedar/tree/main/cedar-language-server).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/inline-errors-dark.png">
  <img alt="A Cedar policy in Neovim, with an error explained below the line it's on and a tip in the statusline" src="docs/img/inline-errors-light.png" width="796">
</picture>

## Install

The plugin needs Neovim 0.12 and `cedar-language-server` on `$PATH`.
The server isn't on crates.io, so Cargo builds it from a Cedar release tag:

```sh
cargo install --locked --git https://github.com/cedar-policy/cedar --tag v4.16.0 cedar-language-server
```

Then add the plugin to `init.lua`:

```lua
vim.pack.add({ 'https://github.com/micahhausler/cedar.nvim' })
vim.lsp.enable('cedar')
```

Highlighting works without the server.

## Commands

| Command | Effect |
| --- | --- |
| `:CedarFormat` | Formats the policy file; Cedar has no schema formatter |
| `:CedarTranslate` | Shows the current schema in its other format, Cedar or JSON |

## Schemas

A policy is checked for syntax alone until it has a schema.
The plugin uses the schema in the nearest directory that has one, from the policy's directory up to the Git root.
If that directory has several, `:CedarSchema` chooses one.

| Command | Effect |
| --- | --- |
| `:CedarSchema` | Picks from every schema in the repository |
| `:CedarSchema {path}` | Uses the schema at `{path}` |
| `:CedarSchema!` | Removes the schema |

`*.cedarschema.json` and `*.cedarentities.json` files are also validated.

## Options

Both options are off by default and apply only to Cedar files.
They go in `init.lua`, before `vim.lsp.enable`:

```lua
vim.g.cedar = { inline_errors = true, tips = true }
```

`inline_errors` shows the current line's errors below it, wrapped to the window, with the Cedar code in them highlighted.

`tips` suggests keys and commands that apply at the cursor, such as `gra` on an error with a fix.
The tips rotate every 30 seconds and appear wherever the statusline includes them:

```lua
vim.o.statusline = "%<%f %m%= %{v:lua.require'cedar'.tip()} %l:%c "
```

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) covers running the tests and the plugin's layout.

## License

Apache 2.0; see [LICENSE](LICENSE).
