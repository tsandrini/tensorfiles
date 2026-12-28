--- In-process language server for Strudel buffers: completion and hover out of
--- the reference that strudel.cc itself completes from.
local M = {}

local CompletionItemKind = vim.lsp.protocol.CompletionItemKind

---@class strudel.Reference
---@field functions lsp.CompletionItem[]
---@field sounds lsp.CompletionItem[]
---@field banks lsp.CompletionItem[]
---@field by_name table<string, { signature: string, doc: string }>

---@type strudel.Reference?
local reference

---@param entries { name: string, kind: string }[]
---@return lsp.CompletionItem[]
local function value_items(entries)
  return vim.tbl_map(function(entry)
    return { label = entry.name, kind = CompletionItemKind.Value, detail = entry.kind }
  end, entries)
end

---@return strudel.Reference
local function load()
  if reference then
    return reference
  end

  local path = vim.api.nvim_get_runtime_file("lua/strudel_reference/data.json", false)[1]
  local data = vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  local by_name = {}

  local functions = vim.tbl_map(function(entry)
    by_name[entry.name] = entry
    return {
      label = entry.name,
      kind = CompletionItemKind.Function,
      detail = entry.signature,
      documentation = { kind = "markdown", value = entry.doc },
    }
  end, data.functions)

  reference = {
    functions = functions,
    sounds = value_items(data.sounds),
    banks = value_items(data.banks),
    by_name = by_name,
  }
  return reference
end

--- The line a request points into and the byte offset of its position.
---@param params lsp.TextDocumentPositionParams
---@return string line
---@return integer col
local function locate(params)
  local bufnr = vim.uri_to_bufnr(params.textDocument.uri)
  local row = params.position.line
  local line = vim.api.nvim_buf_get_lines(bufnr, row, row + 1, false)[1] or ""
  return line, vim.str_byteindex(line, "utf-16", params.position.character, false)
end

--- What fits in front of the cursor: sounds in `s("…")`, banks in `bank("…")`,
--- nothing in other strings and comments, functions anywhere else.
---@param before string the line up to the cursor
---@return lsp.CompletionItem[]
function M.complete(before)
  local items = load()
  local quote, call
  for i = 1, #before do
    local char = before:sub(i, i)
    if quote then
      quote = char ~= quote and quote or nil
    elseif char:match("[\"'`]") then
      quote, call = char, before:sub(1, i - 1):match("([%w_]+)%(%s*$")
    elseif before:sub(i, i + 1) == "//" then
      return {}
    end
  end

  if not quote then
    return items.functions
  end
  return ({ s = items.sounds, sound = items.sounds, bank = items.banks })[call] or {}
end

local handlers = {
  initialize = function()
    return {
      capabilities = {
        completionProvider = { triggerCharacters = { ".", '"', "'", "`" } },
        hoverProvider = true,
      },
      serverInfo = { name = "strudel" },
    }
  end,

  ["textDocument/completion"] = function(params)
    local line, col = locate(params)
    return { isIncomplete = false, items = M.complete(line:sub(1, col)) }
  end,

  ["textDocument/hover"] = function(params)
    local line, col = locate(params)
    for from, word, to in line:gmatch("()([%w_]+)()") do
      local entry = from <= col + 1 and col + 1 < to and load().by_name[word]
      if entry then
        local value = ("```javascript\n%s\n```\n\n%s"):format(entry.signature, entry.doc)
        return { contents = { kind = "markdown", value = value } }
      end
    end
  end,
}

---@param dispatchers vim.lsp.rpc.Dispatchers
---@return vim.lsp.rpc.PublicClient
local function serve(dispatchers)
  local closing, request_id = false, 0
  return {
    request = function(method, params, callback)
      request_id = request_id + 1
      local handler = handlers[method]
      callback(nil, handler and handler(params) or nil)
      return true, request_id
    end,
    notify = function(method)
      if method == "exit" then
        closing = true
        dispatchers.on_exit(0, 0)
      end
      return true
    end,
    is_closing = function()
      return closing
    end,
    terminate = function()
      closing = true
    end,
  }
end

--- Attach the server to every buffer of the `strudel` filetype.
function M.setup()
  vim.lsp.config("strudel", { cmd = serve, filetypes = { "strudel" } })
  vim.lsp.enable("strudel")
end

return M
