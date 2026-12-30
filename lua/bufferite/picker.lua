---Shows the most used buffers, with snacks.nvim if it is there and
---vim.ui.select otherwise.
local M = {}

---@return table[]
local function find(config)
  local current = vim.api.nvim_get_current_buf()
  local items = {}
  for rank, entry in ipairs(require("bufferite.tracker").list(config.limit)) do
    local name = vim.api.nvim_buf_get_name(entry.buf)
    local mark = vim.api.nvim_buf_get_mark(entry.buf, '"')
    items[rank] = {
      rank = rank,
      uses = entry.score, -- not "score", snacks overwrites that one
      buf = entry.buf,
      file = name,
      text = vim.fn.fnamemodify(name, ":~:."),
      current = entry.buf == current,
      modified = vim.bo[entry.buf].modified,
      pos = mark[1] > 0 and mark or nil,
    }
  end
  return items
end

---Digits jump straight to a rank while the prompt is empty. Once you are
---searching they are typed as usual.
---@param key string
local function digit(key)
  local rank = key == "0" and 10 or tonumber(key)
  return function(picker)
    if picker.input:get() == "" then
      for idx, item in ipairs(picker:items()) do
        if item.rank == rank then
          picker.list:view(idx)
          picker:action("confirm")
          return
        end
      end
    end
    if vim.fn.mode():sub(1, 1) == "i" then
      vim.api.nvim_feedkeys(key, "n", false)
    end
  end
end

local function open_snacks(config)
  local actions, input_keys, list_keys = {}, {}, {}
  for n = 0, 9 do
    local key, name = tostring(n), "bufferite_" .. n
    actions[name] = digit(key)
    input_keys[key] = { name, mode = { "n", "i" } }
    list_keys[key] = name
  end
  input_keys["<c-x>"] = { "bufdelete", mode = { "n", "i" } }
  list_keys["<c-x>"] = "bufdelete"
  actions.bufferite_drop = function(picker)
    for _, item in ipairs(picker:selected({ fallback = true })) do
      require("bufferite.tracker").drop(item.buf)
    end
    picker:refresh()
  end
  actions.bufferite_reset = function(picker)
    vim.api.nvim_win_call(picker.main, require("bufferite.tracker").reset)
    picker:close()
    vim.notify("List cleared", vim.log.levels.INFO, { title = "Bufferite" })
  end
  input_keys["D"] = { "bufferite_reset", mode = "n" }
  list_keys["D"] = "bufferite_reset"
  input_keys["d"] = { "bufferite_drop", mode = "n", nowait = true }
  list_keys["d"] = { "bufferite_drop", nowait = true }

  local root = require("bufferite.tracker").root()
  Snacks.picker.pick(vim.tbl_deep_extend("force", {
    source = "bufferite",
    title = root and "Bufferite: " .. vim.fs.basename(root) or "Bufferite",
    -- Start in the list so that j, k and d work right away.
    focus = "list",
    finder = function(_, ctx)
      -- The picker window has focus by now, so ask for the window behind it.
      return vim.api.nvim_win_call(ctx.picker.main, function()
        return find(config)
      end)
    end,
    format = function(item, picker)
      local ret = {
        { ("%2d "):format(item.rank), "SnacksPickerBufNr" },
        { (item.current and "%" or " ") .. (item.modified and "+" or " ") .. " ", "SnacksPickerBufFlags" },
      }
      vim.list_extend(ret, Snacks.picker.format.filename(item, picker))
      ret[#ret + 1] = { (" %d×"):format(item.uses), "SnacksPickerComment" }
      return ret
    end,
    -- You are already in the current buffer, so start on the best other one.
    on_show = function(picker)
      local first = picker:items()[1]
      if first and first.current and picker:count() > 1 then
        picker.list:view(2)
      end
    end,
    actions = actions,
    win = { input = { keys = input_keys }, list = { keys = list_keys } },
  }, config.picker))
end

local function open_select(config)
  vim.ui.select(find(config), {
    prompt = "Bufferite",
    format_item = function(item)
      return ("%s%s (%d×)"):format(item.text, item.modified and " +" or "", item.uses)
    end,
  }, function(item)
    if item then
      vim.api.nvim_set_current_buf(item.buf)
    end
  end)
end

---@param config bufferite.Config
function M.open(config)
  if #require("bufferite.tracker").list(config.limit) == 0 then
    vim.notify("No used buffers yet", vim.log.levels.INFO, { title = "Bufferite" })
    return
  end
  local snacks = rawget(_G, "Snacks")
  if snacks and snacks.picker then
    open_snacks(config)
  else
    open_select(config)
  end
end

return M
