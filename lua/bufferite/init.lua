---Bufferite: your most used files, ranked automatically.
local M = {}

---@class bufferite.Config
M.defaults = {
  ---Key that opens the list. Set to false to define your own mapping.
  ---@type string|false
  key = "<leader>;",
  ---"repo" keeps one list per Git repository and shows the one of the file you
  ---are in, "all" keeps a single list.
  ---@type "repo"|"all"
  scope = "repo",
  ---How many files to show.
  limit = 10,
  ---How long you have to stay in a buffer before it counts as a visit.
  ---Keeps buffers you only cycle through from climbing the list.
  dwell_ms = 1000,
  ---Also count every save. Turn this off if you use an autosave plugin.
  count_saves = true,
  ---Keep the lists when Neovim exits.
  persist = true,
  ---Scores halve after this many days without use. Set to false to never fade.
  ---@type number|false
  half_life_days = 7,
  ---Extra options for the snacks picker, e.g. { layout = "select" }.
  picker = {},
}

---@type bufferite.Config
M.config = vim.deepcopy(M.defaults)

---@param opts? bufferite.Config
function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
  require("bufferite.tracker").start(M.config)

  vim.api.nvim_create_user_command("Bufferite", function()
    M.open()
  end, { desc = "Most used files", force = true })

  if M.config.key then
    vim.keymap.set("n", M.config.key, M.open, { desc = "Bufferite (most used files)" })
  end
end

---Open the list of most used files.
function M.open()
  require("bufferite.picker").open(M.config)
end

---Most used files of the current repository, best first.
---@return bufferite.Entry[]
function M.list()
  local tracker = require("bufferite.tracker")
  return tracker.list(tracker.current(), M.config.limit)
end

---Take a file off the list without closing it.
---@param buf? integer defaults to the current buffer
function M.drop(buf)
  local tracker = require("bufferite.tracker")
  local file = tracker.file(buf or vim.api.nvim_get_current_buf())
  if file then
    tracker.drop(tracker.current(), { file })
  end
end

---Empty the list of the current repository.
function M.reset()
  local tracker = require("bufferite.tracker")
  tracker.reset(tracker.current())
end

return M
