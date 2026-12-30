---Keeps one table of scores per repository, on disk if persist is on.
---Every change is read, applied and written right away. That way nothing is
---lost in a crash and several Neovim instances can share a repository.
local M = {}

---@class bufferite.Record
---@field score number score at the time of the last use
---@field time number when that was, in seconds

---@alias bufferite.Records table<string, bufferite.Record> by absolute path

M.persist = true

---Scores that are not on disk: persist is off or writing failed.
---@type table<string, bufferite.Records>
local memory = {}

---@param key string
local function path(key)
  return vim.fs.joinpath(vim.fn.stdpath("data"), "bufferite", vim.fn.sha256(key) .. ".json")
end

---@param file string
---@param text string
local function write(file, text)
  vim.fn.mkdir(vim.fs.dirname(file), "p")
  -- Write to the side and rename, so that nobody reads half a file.
  local tmp = ("%s.%d"):format(file, vim.uv.os_getpid())
  local handle = assert(io.open(tmp, "w"))
  local ok, err = handle:write(text)
  handle:close()
  assert(ok, err)
  assert(vim.uv.fs_rename(tmp, file))
end

---@param key string
---@return bufferite.Records
function M.load(key)
  if memory[key] or not M.persist then
    return memory[key] or {}
  end
  local handle = io.open(path(key), "r")
  if not handle then
    return {}
  end
  local text = handle:read("*a")
  handle:close()
  local ok, data = pcall(vim.json.decode, text)
  return ok and type(data) == "table" and type(data.files) == "table" and data.files or {}
end

---@param key string
---@param records bufferite.Records
function M.save(key, records)
  if M.persist then
    local ok, err = pcall(write, path(key), vim.json.encode({ key = key, files = records }))
    if ok then
      memory[key] = nil
      return
    end
    vim.notify_once("Could not save scores: " .. tostring(err), vim.log.levels.WARN, { title = "Bufferite" })
  end
  memory[key] = records
end

return M
