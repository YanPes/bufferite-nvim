---Counts how often each buffer is used during this Neovim session.
local M = {}

---@class bufferite.Entry
---@field buf integer
---@field score integer visits plus saves
---@field seen integer grows with every use, breaks ties by recency

---@type table<integer, bufferite.Entry>
local entries = {}
local clock = 0
---Last buffer counted as visited, so that returning from a picker or a
---terminal to the same file is not a new visit.
---@type integer?
local last_visited
---Identifies the newest pending visit, older timers do nothing.
local pending = 0
---@type "repo"|"session"
local scope = "repo"

---@param path string
local function real(path)
  return vim.uv.fs_realpath(path) or path
end

---Repository of the working directory. Going by the working directory and not
---by the current file keeps the list stable while you look into a dependency.
---@return string? root nil if the list is not limited to a repository
function M.root()
  local root = scope == "repo" and vim.fs.root(vim.fn.getcwd(), ".git")
  return root and real(root) or nil
end

---@param buf integer
---@param root string?
local function in_scope(buf, root)
  return not root or vim.startswith(real(vim.api.nvim_buf_get_name(buf)), root .. "/")
end

---Only listed, named, normal files count. That leaves out pickers, explorers,
---terminals, help pages and the like.
---@param buf integer
local function trackable(buf)
  return vim.api.nvim_buf_is_valid(buf)
    and vim.bo[buf].buflisted
    and vim.bo[buf].buftype == ""
    and vim.api.nvim_buf_get_name(buf) ~= ""
end

---@param buf integer
local function bump(buf)
  clock = clock + 1
  local entry = entries[buf] or { buf = buf, score = 0, seen = 0 }
  entry.score = entry.score + 1
  entry.seen = clock
  entries[buf] = entry
end

---@param dwell_ms integer
local function visit(dwell_ms)
  pending = pending + 1
  local id = pending
  vim.defer_fn(function()
    local buf = vim.api.nvim_get_current_buf()
    if id ~= pending or buf == last_visited or not trackable(buf) then
      return
    end
    last_visited = buf
    bump(buf)
  end, dwell_ms)
end

---@param config bufferite.Config
function M.start(config)
  scope = config.scope
  local group = vim.api.nvim_create_augroup("bufferite", { clear = true })

  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function()
      visit(config.dwell_ms)
    end,
  })

  if config.count_saves then
    vim.api.nvim_create_autocmd("BufWritePost", {
      group = group,
      callback = function(args)
        if trackable(args.buf) then
          bump(args.buf)
        end
      end,
    })
  end

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(args)
      entries[args.buf] = nil
      if last_visited == args.buf then
        last_visited = nil
      end
    end,
  })

  -- The plugin may load after the first file is already open.
  visit(config.dwell_ms)
end

---Closed buffers are skipped but keep their score, so reopening a file
---restores its rank.
---@param limit integer
---@return bufferite.Entry[]
function M.list(limit)
  local ret = {} ---@type bufferite.Entry[]
  local root = M.root()
  for buf, entry in pairs(entries) do
    if trackable(buf) and in_scope(buf, root) then
      ret[#ret + 1] = vim.deepcopy(entry)
    end
  end
  table.sort(ret, function(a, b)
    if a.score ~= b.score then
      return a.score > b.score
    end
    return a.seen > b.seen
  end)
  return vim.list_slice(ret, 1, limit)
end

---Take a buffer off the list without closing it. It starts again from zero
---the next time it is used.
---@param buf integer
function M.drop(buf)
  entries[buf] = nil
end

---Set the scores of all files in scope back to zero. The buffer you are in stays off the list until
---you save it or come back to it, same as with drop.
function M.reset()
  local root = M.root()
  for buf in pairs(entries) do
    if in_scope(buf, root) then
      entries[buf] = nil
    end
  end
end

return M
