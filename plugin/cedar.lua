vim.filetype.add({ extension = { cedar = 'cedar', cedarschema = 'cedarschema' } })

vim.api.nvim_create_user_command('CedarSchema', function(args)
  local cedar = require('cedar')
  if args.bang then
    cedar.set_schema(0, nil)
  elseif args.args ~= '' then
    cedar.set_schema(0, args.args)
  else
    cedar.pick_schema(0)
  end
end, { bang = true, nargs = '?', complete = 'file', desc = 'Set, pick, or remove (!) the Cedar schema' })

vim.api.nvim_create_user_command('CedarTranslate', function()
  require('cedar').translate(0)
end, { desc = 'Show the Cedar schema in its other format (Cedar or JSON)' })

vim.api.nvim_create_user_command('CedarFormat', function()
  require('cedar').format(0)
end, { desc = 'Format the Cedar policy or schema file' })
