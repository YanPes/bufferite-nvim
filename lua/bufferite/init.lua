---Bufferite: your most used buffers, ranked automatically.
local M = {}

---@class bufferite.Config
M.defaults = {
  ---Key that opens the list. Set to false to define your own mapping.
  ---@type string|false
  key = "<leader>;",
  ---"repo" lists only files from the Git repository of the working directory,
  ---"session" lists every file. Outside a repository all files are listed.
  ---@type "repo"|"session"
  scope = "repo",
  ---How many buffers to show.
  limit = 10,
  ---How long you have to stay in a buffer before it counts as a visit.
  ---Keeps buffers you only cycle through from climbing the list.
  dwell_ms = 1000,
  ---Also count every save. Turn this off if you use an autosave plugin.
  count_saves = true,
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
  end, { desc = "Most used buffers", force = true })

  if M.config.key then
    vim.keymap.set("n", M.config.key, M.open, { desc = "Bufferite (most used buffers)" })
  end
end

---Open the list of most used buffers.
function M.open()
  require("bufferite.picker").open(M.config)
end

---Most used buffers, best first.
---@return bufferite.Entry[]
function M.list()
  return require("bufferite.tracker").list(M.config.limit)
end

---Take a buffer off the list without closing it.
---@param buf? integer defaults to the current buffer
function M.drop(buf)
  require("bufferite.tracker").drop(buf or vim.api.nvim_get_current_buf())
end

---Set the scores of all files in scope back to zero, which empties the list.
function M.reset()
  require("bufferite.tracker").reset()
end

return M
