local M = {}

local function notify(msg, level)
  vim.notify('cedar: ' .. msg, level or vim.log.levels.INFO)
end

local function resolve(buf)
  return (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
end

local function get_client(buf)
  local client = vim.lsp.get_clients({ bufnr = buf, name = 'cedar' })[1]
  if not client then
    notify('cedar-language-server is not attached to this buffer', vim.log.levels.WARN)
  end
  return client
end

local function is_schema(name)
  return vim.endswith(name, '.cedarschema') or vim.endswith(name, '.cedarschema.json')
end

local function takes_schema(name)
  return vim.endswith(name, '.cedar') or vim.endswith(name, '.cedarentities.json')
end

function M.is_cedar_json(name)
  return vim.endswith(name, '.cedarschema.json') or vim.endswith(name, '.cedarentities.json')
end

function M.root(name)
  return vim.fs.root(name, '.git') or vim.fs.dirname(name)
end

-- drops x.cedarschema.json when x.cedarschema exists
local function dedupe(paths)
  local seen = {}
  for _, p in ipairs(paths) do
    seen[p] = true
  end
  return vim.tbl_filter(function(p)
    return not (vim.endswith(p, '.json') and seen[p:sub(1, -6)])
  end, paths)
end

--- Schemas in the nearest directory that has any, from the file up to the root.
function M.nearby_schemas(name)
  local root = M.root(name)
  local dir = vim.fs.dirname(name)
  while true do
    local found = {}
    for entry, kind in vim.fs.dir(dir) do
      if kind ~= 'directory' and is_schema(entry) then
        found[#found + 1] = vim.fs.joinpath(dir, entry)
      end
    end
    if #found > 0 then
      return dedupe(found)
    end
    local parent = vim.fs.dirname(dir)
    if dir == root or parent == dir then
      return {}
    end
    dir = parent
  end
end

-- The server handles messages concurrently and ignores an association that
-- overtakes didOpen, so confirm it through the code lens and retry.
local function associate(client, buf, path, attempt)
  local uri = vim.uri_from_bufnr(buf)
  client:request('workspace/executeCommand', {
    command = 'cedar.associateSchema',
    arguments = { { document_uri = uri, schema_uri = path and vim.uri_from_fname(path) or vim.NIL } },
  }, function()
    if not path or not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    client:request('textDocument/codeLens', { textDocument = { uri = uri } }, function(_, lenses)
      local lens = lenses and lenses[1]
      if lens and vim.startswith(lens.command.title, 'Schema:') then
        return
      end
      if attempt >= 10 then
        notify('could not load schema ' .. path, vim.log.levels.ERROR)
        return
      end
      vim.defer_fn(function()
        if vim.api.nvim_buf_is_valid(buf) and vim.b[buf].cedar_schema == path then
          associate(client, buf, path, attempt + 1)
        end
      end, 50)
    end, buf)
  end, buf)
end

--- Validate a policy or entities buffer against a schema; nil removes it.
function M.set_schema(buf, path)
  buf = resolve(buf)
  if not takes_schema(vim.api.nvim_buf_get_name(buf)) then
    return notify('only policy and entities files take a schema', vim.log.levels.WARN)
  end
  if path then
    path = vim.fs.normalize(vim.fn.fnamemodify(path, ':p'))
    if not is_schema(path) or vim.fn.filereadable(path) == 0 then
      return notify('not a readable .cedarschema or .cedarschema.json file: ' .. path, vim.log.levels.ERROR)
    end
  end
  local client = get_client(buf)
  if client then
    vim.b[buf].cedar_schema = path
    associate(client, buf, path, 1)
  end
end

function M.auto_schema(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if not takes_schema(name) then
    return
  end
  local schemas = vim.b[buf].cedar_schema and { vim.b[buf].cedar_schema } or M.nearby_schemas(name)
  if #schemas == 1 then
    M.set_schema(buf, schemas[1])
  elseif #schemas > 1 then
    notify('several schemas found; choose one with :CedarSchema')
  end
end

local inline_ns = vim.api.nvim_create_namespace('cedar.inline_errors')
local severity_hl = {
  'DiagnosticVirtualLinesError',
  'DiagnosticVirtualLinesWarn',
  'DiagnosticVirtualLinesInfo',
  'DiagnosticVirtualLinesHint',
}

local scratch

--- Highlight group for each byte of a Cedar snippet, from the cedar syntax file.
local function snippet_groups(code)
  if not (scratch and vim.api.nvim_buf_is_valid(scratch)) then
    scratch = vim.api.nvim_create_buf(false, true)
    vim.bo[scratch].syntax = 'cedar'
  end
  vim.api.nvim_buf_set_lines(scratch, 0, -1, false, { code })
  local groups = {}
  vim.api.nvim_buf_call(scratch, function()
    for i = 1, #code do
      groups[i] = vim.fn.synIDattr(vim.fn.synID(1, i, 1), 'name')
    end
  end)
  -- a bare name has no context for the syntax file to go on
  if code:match('^[%w_:]+$') then
    local group = code:find('::', 1, true) and 'cedarType' or 'Identifier'
    for i = 1, #code do
      groups[i] = group
    end
  end
  return groups
end

--- Split a message into lines of { text, group } chunks, at most width wide.
local function message_lines(message, width)
  -- the policy is named by its position in the file, not its @id
  local text = message:gsub('%s*\n%s*', ' '):gsub('^for policy `[^`]*`[,:]%s*', '')
  local groups = {}
  for start, code in text:gmatch('`()([^`]+)`') do
    for i, group in ipairs(snippet_groups(code)) do
      groups[start + i - 1] = group
    end
  end

  local ranges = {}
  for first, last in text:gmatch('()%S+()') do
    local range = ranges[#ranges]
    if range and vim.fn.strdisplaywidth(text:sub(range[1], last - 1)) <= width then
      range[2] = last - 1
    else
      ranges[#ranges + 1] = { first, last - 1 }
    end
  end

  return vim.tbl_map(function(range)
    local chunks, from = {}, range[1]
    for i = range[1], range[2] do
      if i == range[2] or (groups[i + 1] or '') ~= (groups[i] or '') then
        chunks[#chunks + 1] = { text:sub(from, i), groups[i] or '' }
        from = i + 1
      end
    end
    return chunks
  end, ranges)
end

local function draw_inline_errors(buf, diag_ns)
  vim.api.nvim_buf_clear_namespace(buf, inline_ns, 0, -1)
  if vim.api.nvim_get_current_buf() ~= buf then
    return
  end
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local errors = vim.tbl_filter(function(d)
    return d.lnum == row
  end, vim.diagnostic.get(buf, { namespace = diag_ns }))
  if #errors == 0 then
    return
  end
  table.sort(errors, function(a, b)
    return a.col < b.col
  end)

  local win = vim.api.nvim_get_current_win()
  local width = vim.api.nvim_win_get_width(win) - vim.fn.getwininfo(win)[1].textoff
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ''
  local virt_lines = {}
  for _, d in ipairs(errors) do
    local marker = '└── '
    local room = math.max(width - 30 - 4, 0)
    local indent = (' '):rep(math.min(vim.fn.strdisplaywidth(line:sub(1, d.col)), room))
    for i, chunks in ipairs(message_lines(d.message, math.max(width - #indent - 4, 10))) do
      table.insert(chunks, 1, { i == 1 and marker or '    ', severity_hl[d.severity] })
      table.insert(chunks, 1, { indent, '' })
      virt_lines[#virt_lines + 1] = chunks
    end
  end
  vim.api.nvim_buf_set_extmark(buf, inline_ns, row, 0, { virt_lines = virt_lines })
end

--- Show the current line's Cedar errors below it when vim.g.cedar.inline_errors is set.
function M.inline_errors(client, buf)
  if not (vim.g.cedar or {}).inline_errors then
    return
  end
  local diag_ns = vim.lsp.diagnostic.get_namespace(client.id)
  local function draw()
    draw_inline_errors(buf, diag_ns)
  end
  vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI', 'DiagnosticChanged', 'BufEnter', 'WinResized' }, {
    group = vim.api.nvim_create_augroup('cedar.inline_errors.' .. buf, { clear = true }),
    buffer = buf,
    callback = draw,
  })
  draw()
end

local function errors_at_cursor(buf)
  local pos = vim.api.nvim_win_get_cursor(0)
  local row, col = pos[1] - 1, pos[2]
  return vim.tbl_filter(function(d)
    local after_start = row > d.lnum or (row == d.lnum and col >= d.col)
    local before_end = row < d.end_lnum or (row == d.end_lnum and col < math.max(d.end_col, d.col + 1))
    return after_start and before_end
  end, vim.diagnostic.get(buf))
end

--- Tips that apply at the cursor, most relevant first.
function M.tips(buf)
  buf = resolve(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if #vim.lsp.get_clients({ bufnr = buf, name = 'cedar' }) == 0 then
    return {}
  end
  local errors = errors_at_cursor(buf)
  if #errors > 0 then
    for _, d in ipairs(errors) do
      if vim.tbl_get(d, 'user_data', 'lsp', 'data') then
        return { 'Try `gra` to apply the fix' }
      end
    end
    return { 'Try `<C-w>d` for the full error', 'Try `]d` for the next error' }
  end
  local definition = vim.fn.maparg('gd', 'n') ~= '' and 'gd' or '<C-]>'
  if vim.endswith(name, '.cedar') then
    if not vim.b[buf].cedar_schema then
      return { 'Try `:CedarSchema` to choose a schema' }
    end
    return {
      'Try `K` for type info',
      'Try `' .. definition .. '` to go to the definition',
      'Try `gO` to list policies',
      'Try `:CedarFormat` to format this file',
    }
  elseif vim.endswith(name, '.cedarschema') then
    return {
      'Try `:CedarTranslate` to see this schema as JSON',
      'Try `' .. definition .. '` to go to the definition',
      'Try `gO` to list types and actions',
      'Try `:CedarFormat` to format this file',
    }
  elseif is_schema(name) then
    return { 'Try `:CedarTranslate` to see this schema in Cedar syntax' }
  elseif not vim.b[buf].cedar_schema then
    return { 'Try `:CedarSchema` to choose a schema' }
  end
  return {}
end

local tip_ms = 30000
local tip_timer

--- The current tip, for a statusline; empty unless vim.g.cedar.tips is set.
function M.tip()
  if not (vim.g.cedar or {}).tips then
    return ''
  end
  -- statusline expressions run once per window
  local active = tonumber(vim.g.actual_curwin)
  if active and active ~= vim.api.nvim_get_current_win() then
    return ''
  end
  local tips = M.tips(0)
  if #tips == 0 then
    return ''
  end
  if not tip_timer then
    tip_timer = assert(vim.uv.new_timer())
    tip_timer:start(tip_ms, tip_ms, vim.schedule_wrap(function()
      if #vim.lsp.get_clients({ bufnr = 0, name = 'cedar' }) > 0 then
        vim.cmd.redrawstatus()
      end
    end))
  end
  return tips[math.floor(vim.uv.now() / tip_ms) % #tips + 1]
end

function M.pick_schema(buf)
  buf = resolve(buf)
  local root = M.root(vim.api.nvim_buf_get_name(buf))
  local schemas = dedupe(vim.fs.find(is_schema, { path = root, type = 'file', limit = math.huge }))
  if #schemas == 0 then
    return notify('no schema found under ' .. root, vim.log.levels.WARN)
  end
  vim.ui.select(schemas, {
    prompt = 'Cedar schema',
    format_item = function(p)
      return vim.fs.relpath(root, p) or p
    end,
  }, function(choice)
    if choice then
      M.set_schema(buf, choice)
    end
  end)
end

-- replaces only the lines that differ, so the cursor and marks stay put
local function set_lines(buf, new)
  local old = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local hunks = vim.text.diff(table.concat(old, '\n') .. '\n', table.concat(new, '\n') .. '\n', { result_type = 'indices' })
  for i = #hunks, 1, -1 do
    local a, an, b, bn = unpack(hunks[i])
    local first, same = an == 0 and a or a - 1, math.min(an, bn)
    vim.api.nvim_buf_set_lines(buf, first + same, first + an, false, vim.list_slice(new, b + same, b + bn - 1))
    -- nvim_buf_set_lines deletes the marks on lines it replaces
    for k = 0, same - 1 do
      vim.api.nvim_buf_set_text(buf, first + k, 0, first + k, #old[first + k + 1], { new[b + k] })
    end
  end
end

local function format_schema(buf)
  local lines, line = require('cedar.schema_format').format(table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\n'))
  if not lines then
    return notify(('fix the syntax error on line %d before formatting'):format(line), vim.log.levels.WARN)
  end
  set_lines(buf, lines)
end

--- Format a policy with Cedar's formatter, or a schema with the plugin's own.
function M.format(buf)
  buf = resolve(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if vim.endswith(name, '.cedarschema') then
    return format_schema(buf)
  elseif not vim.endswith(name, '.cedar') then
    return notify('only .cedar and .cedarschema files can be formatted', vim.log.levels.WARN)
  end
  local client = get_client(buf)
  if not client then
    return
  end
  local res, err = client:request_sync('textDocument/formatting', {
    textDocument = { uri = vim.uri_from_bufnr(buf) },
    options = { tabSize = vim.lsp.util.get_effective_tabstop(buf), insertSpaces = vim.bo[buf].expandtab },
  }, 2000, buf)
  if not res or res.err then
    return notify('formatting failed: ' .. (err or res.err.message), vim.log.levels.ERROR)
  end
  if not res.result then
    return notify('fix the syntax error before formatting', vim.log.levels.WARN)
  end
  vim.lsp.util.apply_text_edits(res.result, buf, client.offset_encoding)
end

function M.translate(buf)
  buf = resolve(buf)
  if not is_schema(vim.api.nvim_buf_get_name(buf)) then
    return notify('not a schema file', vim.log.levels.WARN)
  end
  local client = get_client(buf)
  if not client then
    return
  end
  client:request('workspace/executeCommand', {
    command = 'cedar.transformSchema',
    arguments = { { schema_uri = vim.uri_from_bufnr(buf) } },
  }, function(err, result)
    if err or not result then
      return notify('could not translate the schema; check its diagnostics', vim.log.levels.ERROR)
    end
    vim.cmd('botright vnew')
    vim.bo.buftype = 'nofile'
    vim.bo.bufhidden = 'wipe'
    vim.bo.swapfile = false
    vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(vim.trim(result.text), '\n'))
    vim.bo.filetype = result.schema_type == 'Json' and 'json' or 'cedarschema'
  end, buf)
end

return M
