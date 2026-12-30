---Shows the most used files, with snacks.nvim if it is there and
---vim.ui.select otherwise.
local M = {}

---@param config bufferite.Config
---@param key string
---@param current integer buffer the list was opened from
local function find(config, key, current)
  local tracker = require("bufferite.tracker")
  local buffers = tracker.buffers()
  local items = {}
  for rank, entry in ipairs(tracker.list(key, config.limit)) do
    local buf = buffers[entry.file]
    local mark = buf and vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_buf_get_mark(buf, '"')
    items[rank] = {
      rank = rank,
      -- Not "score", snacks overwrites that one.
      uses = math.max(1, math.floor(entry.score + 0.5)),
      buf = buf,
      file = entry.file,
      text = vim.fs.relpath(tracker.root(key) or "/", entry.file) or entry.file,
      current = buf == current,
      modified = buf and vim.bo[buf].modified,
      pos = mark and mark[1] > 0 and mark or nil,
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

local function open_snacks(config, key)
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
    require("bufferite.tracker").drop(
      key,
      vim.tbl_map(function(item)
        return item.file
      end, picker:selected({ fallback = true }))
    )
    picker:refresh()
  end
  actions.bufferite_reset = function(picker)
    require("bufferite.tracker").reset(key)
    picker:close()
    vim.notify("List cleared", vim.log.levels.INFO, { title = "Bufferite" })
  end
  input_keys["D"] = { "bufferite_reset", mode = "n" }
  list_keys["D"] = "bufferite_reset"
  input_keys["d"] = { "bufferite_drop", mode = "n", nowait = true }
  list_keys["d"] = { "bufferite_drop", nowait = true }

  local root = require("bufferite.tracker").root(key)
  Snacks.picker.pick(vim.tbl_deep_extend("force", {
    source = "bufferite",
    title = root and "Bufferite: " .. vim.fs.basename(root) or "Bufferite",
    cwd = root, -- show paths relative to the repository
    -- Start in the list so that j, k and d work right away.
    focus = "list",
    finder = function(_, ctx)
      -- The picker window has focus by now, so ask for the window behind it.
      return find(config, key, vim.api.nvim_win_get_buf(ctx.picker.main))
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

local function open_select(config, key)
  vim.ui.select(find(config, key, vim.api.nvim_get_current_buf()), {
    prompt = "Bufferite",
    format_item = function(item)
      return ("%s%s (%d×)"):format(item.text, item.modified and " +" or "", item.uses)
    end,
  }, function(item)
    if item then
      vim.cmd.edit(vim.fn.fnameescape(item.file))
    end
  end)
end

---@param config bufferite.Config
function M.open(config)
  local tracker = require("bufferite.tracker")
  -- Settle on one list now, it must not change while the picker is open.
  local key = tracker.current()
  if #tracker.list(key, config.limit) == 0 then
    vim.notify("No used files yet", vim.log.levels.INFO, { title = "Bufferite" })
    return
  end
  local snacks = rawget(_G, "Snacks")
  if snacks and snacks.picker then
    open_snacks(config, key)
  else
    open_select(config, key)
  end
end

return M
