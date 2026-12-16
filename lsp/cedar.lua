---@type vim.lsp.Config
return {
  cmd = function(dispatchers)
    -- the server writes ./logs into its working directory
    local cwd = vim.fs.joinpath(vim.fn.stdpath('state'), 'cedar')
    vim.fn.mkdir(cwd, 'p')
    return vim.lsp.rpc.start({ 'cedar-language-server' }, dispatchers, { cwd = cwd })
  end,
  filetypes = { 'cedar', 'cedarschema', 'json' },
  root_dir = function(buf, on_dir)
    local name = vim.api.nvim_buf_get_name(buf)
    if vim.bo[buf].filetype == 'json' and not require('cedar').is_cedar_json(name) then
      return
    end
    on_dir(require('cedar').root(name))
  end,
  on_attach = function(client, buf)
    require('cedar').auto_schema(buf)
    require('cedar').inline_errors(client, buf)
  end,
  commands = {
    ['cedar.schemaOptions'] = function(_, ctx)
      require('cedar').pick_schema(ctx.bufnr)
    end,
  },
}
