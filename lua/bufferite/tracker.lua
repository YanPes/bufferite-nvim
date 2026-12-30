---Counts how often each file is used, separately for each repository.
local M = {}
local store = require("bufferite.store")

---@class bufferite.Entry
---@field file string absolute path
---@field score number visits plus saves, faded by age
---@field time number last use

---Keys for files that do not belong to a repository list.
local NO_REPO, ALL = "no repository", "all"
---Below this a file is forgotten.
local MIN_SCORE = 0.05

---@type bufferite.Config
local config
---Last buffer counted as visited, so that returning from a picker or a
---terminal to the same file is not a new visit.
---@type integer?
local last_visited
---Identifies the newest pending visit, older timers do nothing.
local pending = 0

local function now()
  local sec, usec = vim.uv.gettimeofday()
  return sec + usec / 1e6
end

---@param path string
local function real(path)
  return vim.uv.fs_realpath(path) or path
end

---Path of a buffer that counts: a listed, named, normal file. That leaves out
---pickers, explorers, terminals, help pages, commit messages and the like.
---@param buf integer
---@return string?
function M.file(buf)
  if not vim.api.nvim_buf_is_valid(buf) or not vim.bo[buf].buflisted or vim.bo[buf].buftype ~= "" then
    return
  end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" or name:find("^%a[%w+.-]*://") then
    return
  end
  name = real(name)
  return not name:find("/.git/", 1, true) and name or nil
end

---@param path string
---@return string?
local function repo(path)
  return vim.fs.root(real(path), ".git")
end

---@param file string
local function key_of(file)
  return config.scope == "repo" and (repo(file) or NO_REPO) or ALL
end

---Which list to show: the one of the repository the current file is in. In a
---terminal, a dashboard or a file outside any repository, the working directory
---decides.
---@return string key
function M.current()
  if config.scope ~= "repo" then
    return ALL
  end
  local file = M.file(vim.api.nvim_get_current_buf())
  return file and repo(file) or repo(vim.fn.getcwd()) or NO_REPO
end

---@param key string
---@return string? root nil if the list is not about one repository
function M.root(key)
  return key ~= NO_REPO and key ~= ALL and key or nil
end

---Scores halve every half_life_days, so old favorites make room for new ones.
---@param record bufferite.Record
---@param at number
local function faded(record, at)
  if not config.half_life_days then
    return record.score
  end
  return record.score * 0.5 ^ (math.max(0, at - record.time) / (config.half_life_days * 86400))
end

---@param file string
local function bump(file)
  local key, at = key_of(file), now()
  local records = store.load(key)
  for other, record in pairs(records) do
    if faded(record, at) < MIN_SCORE then
      records[other] = nil
    end
  end
  local record = records[file]
  records[file] = { score = (record and faded(record, at) or 0) + 1, time = at }
  store.save(key, records)
end

local function visit()
  pending = pending + 1
  local id = pending
  vim.defer_fn(function()
    local buf = vim.api.nvim_get_current_buf()
    if id ~= pending or buf == last_visited then
      return
    end
    local file = M.file(buf)
    if file then
      last_visited = buf
      bump(file)
    end
  end, config.dwell_ms)
end

---@param opts bufferite.Config
function M.start(opts)
  config = opts
  store.persist = opts.persist
  local group = vim.api.nvim_create_augroup("bufferite", { clear = true })

  vim.api.nvim_create_autocmd("BufEnter", { group = group, callback = visit })

  if config.count_saves then
    vim.api.nvim_create_autocmd("BufWritePost", {
      group = group,
      callback = function(args)
        local file = M.file(args.buf)
        if file then
          bump(file)
        end
      end,
    })
  end

  -- The plugin may load after the first file is already open.
  visit()
end

---Open buffers by path.
---@return table<string, integer>
function M.buffers()
  local ret = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local file = M.file(buf)
    if file then
      ret[file] = buf
    end
  end
  return ret
end

---Files that are gone, for example on another branch, are skipped but keep
---their score.
---@param key string
---@param limit integer
---@return bufferite.Entry[]
function M.list(key, limit)
  local ret, at, buffers = {}, now(), M.buffers() ---@type bufferite.Entry[]
  for file, record in pairs(store.load(key)) do
    if buffers[file] or vim.uv.fs_stat(file) then
      -- Rounded, so that a few minutes of fading do not decide a tie.
      local score = math.floor(faded(record, at) * 100 + 0.5) / 100
      ret[#ret + 1] = { file = file, score = score, time = record.time }
    end
  end
  table.sort(ret, function(a, b)
    if a.score ~= b.score then
      return a.score > b.score
    end
    return a.time > b.time
  end)
  return vim.list_slice(ret, 1, limit)
end

---Take files off the list. They start again from zero the next time they are
---used.
---@param key string
---@param files string[]
function M.drop(key, files)
  local records = store.load(key)
  for _, file in ipairs(files) do
    records[file] = nil
  end
  store.save(key, records)
end

---Empty the list. The file you are in stays off it until you save it or come
---back to it, same as with drop.
---@param key string
function M.reset(key)
  store.save(key, {})
end

return M
