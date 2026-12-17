-- A formatter for Cedar schema syntax. It only moves whitespace, so every token and comment survives.
local M = {}

local width = 80

-- Tokens carry the comments before them, and whether a blank line came first.
local function lex(src)
  local toks, comments = {}, {}
  local pos, line = 1, 1
  while true do
    local space = src:match('^%s*', pos)
    local _, newlines = space:gsub('\n', '')
    pos, line = pos + #space, line + newlines
    local item = { line = line, own_line = newlines > 0, blank = newlines > 1 }
    local comment = src:match('^//[^\r\n]*', pos)
    if comment then
      item.text = vim.trim(comment)
      comments[#comments + 1] = item
      pos = pos + #comment
    else
      item.comments, comments = comments, {}
      toks[#toks + 1] = item
      if pos > #src then
        item.kind, item.text = 'eof', ''
        return toks
      end
      local text = src:match('^[A-Za-z_][A-Za-z0-9_]*', pos)
      item.kind = text and 'ident' or nil
      if not text and src:sub(pos, pos) == '"' then
        local stop = pos + 1
        while stop <= #src and src:sub(stop, stop) ~= '"' do
          stop = stop + (src:sub(stop, stop) == '\\' and 2 or 1)
        end
        if stop > #src then
          error({ line = line }, 0)
        end
        text, item.kind = src:sub(pos, stop), 'string'
        line = line + select(2, text:gsub('\n', ''))
      end
      text = text or src:match('^::', pos) or src:match('^[,;:{}%[%]<>=?@()]', pos)
      if not text then
        error({ line = line }, 0)
      end
      item.text, item.kind = text, item.kind or text
      pos = pos + #text
    end
  end
end

local P = {}
P.__index = P

function P:is(text, ahead)
  local tok = self.toks[self.i + (ahead or 0)]
  return tok ~= nil and tok.text == text
end

function P:write(text)
  self.lines[#self.lines] = self.lines[#self.lines] .. text
end

function P:newline(blank)
  if #self.lines == 1 and self.lines[1] == '' then
    return
  end
  if blank then
    self.lines[#self.lines + 1] = ''
  end
  self.lines[#self.lines + 1] = ''
end

function P:indent()
  self:write(('  '):rep(self.depth + (self.mid and 1 or 0)))
end

function P:flush_comments()
  local tok = self.toks[self.i]
  for n, c in ipairs(tok.comments) do
    if n == 1 and not c.own_line and self.i > 1 then
      self:write(' ' .. c.text)
    else
      self:newline((c.blank or self.want_blank) and not self.opened)
      self:indent()
      self:write(c.text)
      self.want_blank = false
      self.opened = false
    end
    self.broken = true
  end
  tok.comments = {}
end

--- Write the current token, after `sep` unless it starts a line.
function P:take(sep)
  self:flush_comments()
  local tok = self.toks[self.i]
  if self.broken then
    self:newline((tok.blank or self.want_blank) and not self.opened and not self.mid and tok.text ~= '}' and tok.text ~= ']')
    self:indent()
    self.want_blank = false
  else
    self:write(sep or '')
  end
  self:write(tok.text)
  self.broken, self.opened, self.mid = false, false, true
  self.i = self.i + 1
end

function P:fail()
  error({ line = self.toks[self.i].line }, 0)
end

function P:expect(text, sep)
  if not self:is(text) then
    self:fail()
  end
  self:take(sep)
end

--- End the line; the next token starts a new item.
function P:item_end()
  self.broken, self.mid = true, false
end

function P:ident(sep)
  if self.toks[self.i].kind ~= 'ident' then
    self:fail()
  end
  self:take(sep)
end

function P:name(sep)
  if self.toks[self.i].kind == 'string' then
    return self:take(sep)
  end
  self:ident(sep)
end

function P:string(sep)
  if self.toks[self.i].kind ~= 'string' then
    self:fail()
  end
  self:take(sep)
end

--- A path of identifiers, or with `eid` an action name, whose path ends in a string.
function P:path(sep, eid)
  if eid and self.toks[self.i].kind == 'string' then
    return self:take(sep)
  end
  self:ident(sep)
  while self:is('::') do
    self:take()
    if eid and self.toks[self.i].kind == 'string' then
      return self:take()
    end
    self:ident()
    if eid and not self:is('::') then
      self:fail()
    end
  end
end

function P:commas(item, sep)
  item(self, sep)
  while self:is(',') do
    self:take()
    item(self, ' ')
  end
end

--- Whether the list at the cursor fits on this line.
function P:list_fits()
  -- after a comment, the list starts a line of its own
  local length = self.broken and 2 * (self.depth + 1) or vim.api.nvim_strwidth(self.lines[#self.lines]) + 1
  local commas = 0
  for i = self.i, #self.toks do
    local tok = self.toks[i]
    if i > self.i and #tok.comments > 0 then
      return false
    end
    length = length + vim.api.nvim_strwidth(tok.text) + (tok.text == ',' and 1 or 0)
    if tok.text == ']' then
      return self.toks[i - 1].text ~= ',' and (commas == 0 or length < width)
    end
    commas = commas + (tok.text == ',' and 1 or 0)
  end
  return false
end

--- Items between brackets or braces, one per line unless `inline`.
function P:group(open, close, sep, item, inline)
  self:expect(open, sep)
  if self:is(close) and #self.toks[self.i].comments == 0 then
    return self:take()
  end
  if not inline then
    self.depth = self.depth + 1
    self:item_end()
    self.opened = true
  end
  while not self:is(close) do
    item(self)
    if not self:is(',') then
      break
    end
    self:take()
    if inline then
      self:write(' ')
    else
      self:item_end()
    end
  end
  if not inline then
    self.mid = false
    self:flush_comments()
    self.depth = self.depth - 1
    self.broken, self.mid = true, false
  end
  self:expect(close)
end

function P:list(sep, item)
  if not self:is('[') then
    return item(self, sep)
  end
  self:flush_comments()
  self:group('[', ']', sep, item, self:list_fits())
end

function P:annotations()
  while self:is('@') do
    self:take()
    self:ident()
    if self:is('(') then
      self:take()
      self:string()
      self:expect(')')
    end
    self:item_end()
  end
end

local function attribute(self)
  self:annotations()
  self:name()
  if self:is('?') then
    self:take()
  end
  self:expect(':')
  self:type(' ')
end

function P:type(sep)
  if self:is('{') then
    self:group('{', '}', sep, attribute)
  elseif self:is('Set') and self:is('<', 1) then
    self:take(sep)
    self:take()
    self:type()
    self:expect('>')
  else
    self:path(sep)
  end
end

local function entity_path(self, sep)
  self:path(sep)
end

local function action_name(self, sep)
  self:path(sep, true)
end

local function applies_to(self)
  local context = self:is('context')
  if not (context or self:is('principal') or self:is('resource')) then
    self:fail()
  end
  self:take()
  self:expect(':')
  if context then
    if self:is('Set') and self:is('<', 1) then
      self:fail()
    end
    self:type(' ')
  else
    self:list(' ', entity_path)
  end
end

function P:entity(sep, external)
  self:expect('entity', sep)
  self:commas(self.ident, ' ')
  if self:is('enum') and not external then
    self:take(' ')
    if not self:is('[') or self:is(']', 1) then
      self:fail()
    end
    return self:list(' ', self.string)
  end
  if self:is('in') then
    self:take(' ')
    self:list(' ', entity_path)
  end
  if external then
    return
  end
  if self:is('=') then
    self:take(' ')
    if not self:is('{') then
      self:fail()
    end
  end
  if self:is('{') then
    self:type(' ')
  end
  if self:is('tags') then
    self:take(' ')
    self:type(' ')
  end
end

function P:action(sep, external)
  self:expect('action', sep)
  self:commas(self.name, ' ')
  if self:is('in') then
    self:take(' ')
    if self:is('[') and self:is(']', 1) then
      self:fail()
    end
    self:list(' ', action_name)
  end
  if external then
    return
  end
  if self:is('appliesTo') then
    self:take(' ')
    if self:is('{') and self:is('}', 1) then
      self:fail()
    end
    self:group('{', '}', ' ', applies_to)
  end
  if self:is('attributes') then
    self:take(' ')
    self:expect('{', ' ')
    self:expect('}')
  end
end

function P:declaration()
  if self:is('external') then
    self:take()
    if self:is('entity') then
      self:entity(' ', true)
    else
      self:action(' ', true)
    end
  elseif self:is('entity') then
    self:entity()
  elseif self:is('action') then
    self:action()
  else
    self:expect('type')
    self:ident(' ')
    self:expect('=', ' ')
    self:type(' ')
  end
  self:expect(';')
  self:item_end()
end

function P:namespace()
  self:take()
  self:path(' ')
  self:expect('{', ' ')
  if self:is('}') and #self.toks[self.i].comments == 0 then
    self:take()
  else
    self.depth = self.depth + 1
    self:item_end()
    self.opened = true
    self:declarations('}')
    self:flush_comments()
    self.depth = self.depth - 1
    self:take()
  end
  self:item_end()
  self.want_blank = true
end

--- Declarations up to `close`, with blank lines around multi-line ones and between kinds.
function P:declarations(close)
  local last_kind, last_long
  while not self:is(close) do
    local start = self.lines[1] == '' and 1 or #self.lines + 1
    self:annotations()
    local kind = self.toks[self:is('external') and self.i + 1 or self.i].text
    if close == '' and kind == 'namespace' then
      self:namespace()
    else
      self:declaration()
    end
    local first, blank = start, false
    while self.lines[first] == '' or self.lines[first]:find('^%s*//') do
      blank = blank or self.lines[first] == ''
      first = first + 1
    end
    local long = first < #self.lines
    if last_kind and not blank and (long or last_long or kind ~= last_kind) then
      table.insert(self.lines, start, '')
    end
    last_kind, last_long = kind, long
  end
end

--- Format schema text. Returns its lines, or nil and the line of the first syntax error.
function M.format(src)
  local ok, res = pcall(function()
    local p = setmetatable({ toks = lex(src), i = 1, lines = { '' }, depth = 0 }, P)
    p:declarations('')
    p:flush_comments()
    return vim.split(table.concat(p.lines, '\n'), '\n')
  end)
  if ok then
    return res
  elseif type(res) == 'table' then
    return nil, res.line
  end
  error(res, 0)
end

return M
