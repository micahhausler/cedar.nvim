-- nvim --clean --headless -l tests/run.lua
local repo = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, 'S').source:sub(2))))
vim.opt.rtp:prepend(repo)
vim.cmd('filetype plugin on | syntax on')
vim.cmd.runtime('plugin/cedar.lua')
vim.lsp.enable('cedar')

local messages = {}
vim.notify = function(msg)
  messages[#messages + 1] = msg
end

local failed = 0
local function check(name, ok, detail)
  print((ok and 'ok   ' or 'FAIL ') .. name .. ((not ok and detail) and (': ' .. vim.inspect(detail)) or ''))
  failed = failed + (ok and 0 or 1)
end

local function open(path)
  vim.cmd.edit(vim.fs.joinpath(repo, 'tests/fixtures', path))
  return vim.api.nvim_get_current_buf()
end

local function wait_diags(buf, pattern)
  return vim.wait(5000, function()
    return vim.iter(vim.diagnostic.get(buf)):any(function(d)
      return d.message:find(pattern) ~= nil
    end)
  end, 20)
end

local function group_at(text, nth_char)
  for l, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    local c = line:find(text, 1, true)
    if c then
      return vim.fn.synIDattr(vim.fn.synID(l, c + (nth_char or 0), 1), 'name')
    end
  end
end

local function check_groups(cases)
  for _, c in ipairs(cases) do
    local got = group_at(c[1], c[3])
    check('syntax ' .. c[1], got == c[2], got)
  end
end

local good = open('one/policies/good.cedar')
check('filetype cedar', vim.bo.filetype == 'cedar')
check('commentstring', vim.bo.commentstring == '// %s')
check_groups({
  { '// owners', 'cedarComment' },
  { '@id', 'cedarAnnotation' },
  { 'permit', 'cedarKeyword' },
  { 'principal is', 'cedarVariable' },
  { 'App::User', 'cedarType' },
  { 'App::Group', 'cedarType' },
  { 'resource.owner', 'cedarMember', 9 },
  { '.isInRange', 'cedarMethod', 1 },
  { 'ip("', 'cedarExtension' },
  { 'action: 1', 'cedarKey' },
  { '.action >', 'cedarMember', 1 },
  { '\\n', 'cedarEscape' },
})

local bad = open('one/policies/bad.cedar')
check('schema found in parent directory', wait_diags(bad, 'nmae'), vim.diagnostic.get(bad))
check('valid policy has no diagnostics', #vim.diagnostic.get(good) == 0, vim.diagnostic.get(good))
vim.cmd('CedarSchema!')
check('CedarSchema! clears schema errors', vim.wait(5000, function()
  return #vim.diagnostic.get(bad) == 0
end, 20))
vim.cmd('CedarSchema ' .. vim.fn.fnameescape(repo .. '/tests/fixtures/one/app.cedarschema'))
check('CedarSchema <path> validates again', wait_diags(bad, 'nmae'))

local broken = open('one/policies/syntax.cedar')
check('syntax error reported', vim.wait(5000, function()
  return #vim.diagnostic.get(broken) > 0
end, 20))

open('one/app.cedarschema')
check('filetype cedarschema', vim.bo.filetype == 'cedarschema')
check_groups({
  { 'namespace', 'cedarschemaKeyword' },
  { 'App', 'cedarschemaName' },
  { 'type Address', 'cedarschemaKeyword' },
  { 'type?:', 'cedarschemaKey' },
  { 'entity User', 'cedarschemaKeyword' },
  { 'tags Set', 'cedarschemaKeyword' },
  { 'Set<', 'cedarschemaBuiltin' },
  { 'enum', 'cedarschemaKeyword' },
  { 'appliesTo', 'cedarschemaKeyword' },
  { 'principal:', 'cedarschemaAppliesTo' },
  { 'ipaddr', 'cedarschemaBuiltin' },
  { '"edit doc"', 'cedarschemaString' },
})
vim.wait(5000, function()
  return #vim.lsp.get_clients({ bufnr = 0, name = 'cedar' }) > 0
end, 20)
vim.cmd.CedarTranslate()
check('CedarTranslate opens JSON', vim.wait(5000, function()
  return vim.bo.filetype == 'json'
end, 20))
check('translated JSON parses', pcall(vim.json.decode, table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')))

-- the server has loaded the schema, so an absence of diagnostics means valid
local function wait_schema(buf)
  return vim.wait(5000, function()
    local client = vim.lsp.get_clients({ bufnr = buf, name = 'cedar' })[1]
    local res = client and client:request_sync('textDocument/codeLens', {
      textDocument = { uri = vim.uri_from_bufnr(buf) },
    }, 1000, buf)
    local lens = res and res.result and res.result[1]
    return lens ~= nil and vim.startswith(lens.command.title, 'Schema:')
  end, 20)
end

local function check_valid(path)
  local buf = open(path)
  local loaded = wait_schema(buf)
  vim.wait(100)
  check('valid ' .. path, loaded and #vim.diagnostic.get(buf) == 0, vim.diagnostic.get(buf))
end

for _, dir in ipairs({ 'k8s/policies', 'photos/policies' }) do
  local paths = vim.fn.glob(repo .. '/tests/fixtures/' .. dir .. '/*.cedar', false, true)
  check('fixtures in ' .. dir, #paths > 0)
  for _, path in ipairs(paths) do
    check_valid(dir .. '/' .. vim.fs.basename(path))
  end
end
check_valid('json/good.cedar')
check_valid('json/good.cedarentities.json')

for path, pattern in vim.spairs({
  ['k8s/invalid/unguarded-optional.cedar'] = 'optional attribute `request`',
  ['k8s/invalid/unguarded-tag.cedar'] = 'access to tag',
  ['k8s/invalid/unknown-type.cedar'] = 'core::configmap`',
  ['k8s/invalid/wrong-action.cedar'] = 'applicable action',
  ['photos/invalid/bad-literal.cedar'] = 'IP address',
  ['photos/invalid/type-mismatch.cedar'] = 'expected Long',
  ['photos/invalid/unknown-enum.cedar'] = 'enumerated',
  ['json/bad.cedar'] = 'amdin',
  ['json/bad.cedarentities.json'] = 'admin',
}) do
  local buf = open(path)
  check('invalid ' .. path, wait_diags(buf, pattern), vim.diagnostic.get(buf))
end

for _, path in ipairs({ 'k8s/k8s.cedarschema', 'photos/photos.cedarschema', 'json/app.cedarschema.json' }) do
  local buf = open(path)
  local attached = vim.wait(5000, function()
    return #vim.lsp.get_clients({ bufnr = buf, name = 'cedar' }) > 0
  end, 20)
  vim.wait(100)
  check('valid ' .. path, attached and #vim.diagnostic.get(buf) == 0, vim.diagnostic.get(buf))
end

open('k8s/k8s.cedarschema')
check_groups({
  { 'namespace meta', 'cedarschemaKeyword' },
  { '"annotations"', 'cedarschemaKey' },
  { '__cedar::String', 'cedarschemaBuiltin' },
  { '__cedar::String>', 'cedarschemaBuiltin' },
  { '@apiGroup', 'cedarschemaAnnotation' },
  { '"ConfigMap"', 'cedarschemaString' },
  { 'configmaps', 'cedarschemaName' },
  { '"connect" in', 'cedarschemaString' },
  { 'in [k8s', 'cedarschemaKeyword' },
})
open('photos/policies/expressions.cedar')
check_groups({
  { 'fd00::/8', 'cedarString' },
  { 'duration("30d")', 'cedarExtension' },
  { '.durationSince', 'cedarMethod', 1 },
  { '365', 'cedarNumber' },
  { 'if context', 'cedarConditional' },
  { 'has mfa', 'cedarWordOperator' },
  { 'like', 'cedarWordOperator' },
  { '\\*', 'cedarEscape' },
})
open('photos/policies/templates.cedar')
check_groups({ { '?principal', 'cedarSlot' }, { '?resource', 'cedarSlot' } })

vim.cmd.edit(vim.fs.joinpath(repo, 'tests/fixtures/plain.json'))
vim.wait(200)
check('plain JSON gets no server', vim.bo.filetype == 'json' and #vim.lsp.get_clients({ bufnr = 0 }) == 0)

local function inline_chunks(buf)
  local ns = vim.api.nvim_get_namespaces()['cedar.inline_errors']
  local mark = ns and vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })[1]
  return mark and mark[4].virt_lines or {}
end

local function inline_text(buf)
  return vim.tbl_map(function(chunks)
    return vim.iter(chunks):map(function(c)
      return c[1]
    end):join('')
  end, inline_chunks(buf))
end

local function inline_group(buf, text)
  for _, chunk in ipairs(vim.iter(inline_chunks(buf)):flatten(1):totable()) do
    if chunk[1] == text then
      return chunk[2]
    end
  end
end

local function go_to_error(path, pattern)
  local buf = open(path)
  wait_diags(buf, pattern)
  local d = vim.iter(vim.diagnostic.get(buf)):find(function(e)
    return e.message:find(pattern) ~= nil
  end)
  vim.api.nvim_win_set_cursor(0, { d.lnum + 1, d.col })
  vim.api.nvim_exec_autocmds('CursorMoved', { buffer = buf })
  return buf, d
end

local cedar = require('cedar')
local buf, d = go_to_error('one/policies/bad.cedar', 'nmae')
check('options are off by default', #inline_text(buf) == 0 and cedar.tip() == '')

vim.g.cedar = { inline_errors = true, tips = true }
cedar.inline_errors(vim.lsp.get_clients({ bufnr = buf, name = 'cedar' })[1], buf)
local lines = inline_text(buf)
check('inline error is wrapped', #lines > 1, lines)
check('inline error fits the window', vim.iter(lines):all(function(l)
  return vim.fn.strdisplaywidth(l) <= vim.o.columns
end), lines)
check('inline error keeps the hint', table.concat(lines, ' '):find('did you mean') ~= nil, lines)
check('inline error omits the policy number', not table.concat(lines, ' '):find('policy0'), lines)
check('inline error highlights a type', inline_group(buf, 'App::User') == 'cedarType', inline_chunks(buf))
check('inline error highlights a name', inline_group(buf, 'nmae') == 'Identifier', inline_chunks(buf))
vim.api.nvim_win_set_cursor(0, { 1, 0 })
vim.api.nvim_exec_autocmds('CursorMoved', { buffer = buf })
check('inline error clears on another line', #inline_text(buf) == 0)

vim.cmd('silent! bwipeout! ' .. vim.fn.bufnr('unknown-enum.cedar'))
local enum = go_to_error('photos/invalid/unknown-enum.cedar', 'enumerated')
check('inline error highlights an entity', inline_group(enum, '"owner"') == 'cedarString', inline_chunks(enum))

vim.cmd('silent! bwipeout! ' .. vim.fn.bufnr('unknown-type.cedar'))
buf, d = go_to_error('k8s/invalid/unknown-type.cedar', 'unrecognized entity type')
check('tip for a fixable error', cedar.tip():find('gra', 1, true) ~= nil, cedar.tip())
local client = vim.lsp.get_clients({ bufnr = buf, name = 'cedar' })[1]
local actions = client:request_sync('textDocument/codeAction', {
  textDocument = { uri = vim.uri_from_bufnr(buf) },
  range = d.user_data.lsp.range,
  context = { diagnostics = { d.user_data.lsp } },
}, 2000, buf)
check('the server offers that fix', actions and actions.result and #actions.result > 0, actions)
open('photos/policies/templates.cedar')
wait_schema(vim.api.nvim_get_current_buf())
check('tip for a policy', cedar.tips(0)[1]:find('K', 1, true) ~= nil, cedar.tips(0))
check('tip for an error with no fix', (function()
  go_to_error('photos/invalid/type-mismatch.cedar', 'expected Long')
  return cedar.tips(0)[1]:find('<C-w>d', 1, true) ~= nil
end)(), cedar.tips(0))
open('one/app.cedarschema')
check('tip for a schema', cedar.tips(0)[1]:find('CedarTranslate') ~= nil, cedar.tips(0))
check('tip to format a schema', vim.iter(cedar.tips(0)):any(function(t)
  return t:find('CedarFormat') ~= nil
end), cedar.tips(0))
open('plain.json')
check('no tip outside Cedar files', cedar.tip() == '')

messages = {}
open('many/p.cedar')
check('several schemas prompts for a choice', vim.wait(5000, function()
  return vim.iter(messages):any(function(m)
    return m:find('several schemas') ~= nil
  end)
end, 20), messages)
check('tip for a policy with no schema', cedar.tip():find('CedarSchema') ~= nil, cedar.tip())

local function format(path)
  local b = open(path)
  vim.wait(5000, function()
    return #vim.lsp.get_clients({ bufnr = b, name = 'cedar' }) > 0
  end, 20)
  vim.wait(200)
  local before = vim.api.nvim_buf_get_lines(b, 0, -1, false)
  messages = {}
  vim.cmd.CedarFormat()
  local after = vim.api.nvim_buf_get_lines(b, 0, -1, false)
  return not vim.deep_equal(before, after), messages[1] or '', after
end

local changed, msg, text
changed, msg = format('one/policies/syntax.cedar')
check('CedarFormat reports a syntax error', not changed and msg:find('syntax error') ~= nil, msg)
changed, msg = format('json/app.cedarschema.json')
check('CedarFormat refuses a JSON schema', not changed and msg:find('only .cedar and .cedarschema', 1, true) ~= nil, msg)
changed, _, text = format('k8s/policies/guardrails.cedar')
check('CedarFormat formats a policy and keeps comments', changed and table.concat(text, '\n'):find('// forbid (', 1, true) ~= nil, text)

local schema_format = require('cedar.schema_format')
local function fixture(path)
  return table.concat(vim.fn.readfile(vim.fs.joinpath(repo, 'tests/fixtures', path)), '\n')
end
local messy, formatted = fixture('format/messy.cedarschema'), fixture('format/formatted.cedarschema')
local out = schema_format.format(messy)
check('schema formatter gives the expected layout', out ~= nil and table.concat(out, '\n') == formatted, out)
check('schema formatter changes nothing on a second pass', vim.deep_equal(schema_format.format(formatted), out))
check('schema formatter moves only whitespace', messy:gsub('%s', '') == formatted:gsub('%s', ''))
check('schema formatter keeps comments', vim.iter(messy:gmatch('//[^\n]*')):all(function(c)
  return formatted:find(vim.trim(c), 1, true) ~= nil
end))
check('schema formatter reads CRLF line endings', vim.deep_equal(schema_format.format((messy:gsub('\n', '\r\n'))), out))
for _, path in ipairs({ 'k8s/k8s.cedarschema', 'many/a.cedarschema', 'many/b.cedarschema' }) do
  local src = fixture(path)
  check('schema formatter leaves ' .. path .. ' alone', table.concat(schema_format.format(src) or {}, '\n') == src)
end
for _, src in ipairs({
  'entity A\nentity B;',
  'entity A;\n\nentity # B;',
  'entity A;\nentity B { a: "x };',
  'entity A = B;',
  'entity A enum [];',
  'external entity A {};',
  'external entity A enum ["a"];',
  'namespace N {\nentity A;\n',
  'action a in [];',
  'action a in [App::Action];',
  'action a appliesTo {};',
  'action a appliesTo { principal: A, resource: A, context: Set<Long> };',
  'external action a appliesTo { principal: A, resource: A };',
}) do
  local lines, line = schema_format.format(src)
  check('schema formatter refuses ' .. vim.inspect(src), lines == nil and type(line) == 'number', { lines, line })
end

local long, why = ('C'):rep(62), ('why '):rep(20) .. 'not'
for name, case in vim.spairs({
  ['keeps a list that ends at column 79'] = { 'entity A in [B, ' .. long .. '];', 'entity A in [B, ' .. long .. '];' },
  ['breaks a list that ends at column 80'] = { 'entity A in [B, C' .. long .. '];', 'entity A in [\n  B,\n  C' .. long .. '\n];' },
  ['measures a list after a comment by itself'] = { 'action a in // ' .. why .. '\n[b, c];', 'action a in // ' .. why .. '\n  [b, c];' },
  ['drops a blank line before a bracket'] = { 'entity A enum ["a",\n\n];', 'entity A enum [\n  "a",\n];' },
  ['keeps one-liners together'] = { 'entity A; entity B;\n// c\nentity C;', 'entity A;\nentity B;\n// c\nentity C;' },
  ['separates kinds'] = { 'type T = Long; entity A; action a;', 'type T = Long;\n\nentity A;\n\naction a;' },
  ['puts blank lines around a long declaration'] = {
    'entity A; // a\n// b\nentity B { b: Long }; entity C;',
    'entity A; // a\n\n// b\nentity B {\n  b: Long\n};\n\nentity C;',
  },
  ['adds no second blank line by a comment'] = { 'entity A;\n// a\n\naction a;', 'entity A;\n// a\n\naction a;' },
  ['trims the end of a comment'] = { 'entity A; // a \t \n', 'entity A; // a' },
}) do
  local got = table.concat(schema_format.format(case[1]) or {}, '\n')
  check('schema formatter ' .. name, got == case[2], got)
end

-- a file the server has just opened, so the JSON can only come from its text
local function schema_json(path)
  vim.cmd.edit(path)
  local b = vim.api.nvim_get_current_buf()
  local json
  -- vim.wait's own limit doesn't end a loop that calls request_sync
  local deadline = vim.uv.hrtime() + 5e9
  vim.wait(5000, function()
    local c = vim.lsp.get_clients({ bufnr = b, name = 'cedar' })[1]
    local res = c and c:request_sync('workspace/executeCommand', {
      command = 'cedar.transformSchema',
      arguments = { { schema_uri = vim.uri_from_bufnr(b) } },
    }, 1000, b)
    json = res and res.result and vim.json.decode(res.result.text)
    return json ~= nil or vim.uv.hrtime() > deadline
  end, 50)
  return json
end
local tmp = vim.fn.tempname() .. '.cedarschema'
vim.fn.writefile(out or {}, tmp)
local want = schema_json(vim.fs.joinpath(repo, 'tests/fixtures/format/messy.cedarschema'))
check('formatted schema means the same to Cedar', want ~= nil and vim.deep_equal(schema_json(tmp), want))

-- the formatted fixture with a line to change, one to add, and one to drop
local edited = vim.split(formatted, '\n')
table.remove(edited, vim.fn.index(edited, 'namespace Empty {}'))
edited[vim.fn.index(edited, '  entity Group;') + 1] = 'entity   Group;'
table.insert(edited, 6, '')
local tmp2 = vim.fn.tempname() .. '.cedarschema'
vim.fn.writefile(edited, tmp2)
vim.cmd.edit(tmp2)
vim.fn.search('entity Color')
vim.cmd('normal! ma')
vim.fn.search('entity   Group')
vim.cmd('normal! mb')
vim.fn.search('last in the namespace')
messages = {}
vim.cmd.CedarFormat()
check('CedarFormat formats a schema', table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n') == formatted and #messages == 0, messages)
check('CedarFormat keeps the cursor on its line', vim.api.nvim_get_current_line():find('last in the namespace') ~= nil, vim.api.nvim_get_current_line())
check('CedarFormat keeps marks', vim.fn.getline("'a"):find('entity Color') ~= nil, vim.fn.getline("'a"))
check('CedarFormat keeps marks on lines it changes', vim.fn.getline("'b"):find('entity Group') ~= nil, vim.fn.getline("'b"))
vim.cmd('silent write')
vim.cmd.CedarFormat()
check('CedarFormat leaves a formatted schema unmodified', not vim.bo.modified and #messages == 0, messages)
vim.cmd('silent undo')
check('CedarFormat undoes in one step', vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), edited))
vim.api.nvim_buf_set_lines(0, 1, 2, false, { 'entity Top' })
messages = {}
vim.cmd.CedarFormat()
check('CedarFormat reports a schema syntax error', vim.api.nvim_buf_get_lines(0, 1, 2, false)[1] == 'entity Top' and (messages[1] or ''):find('syntax error on line 4', 1, true) ~= nil, messages)
vim.cmd('bwipeout!')

os.exit(failed == 0 and 0 or 1)
