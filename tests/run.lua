-- Run with: make test
local plugin = vim.fn.getcwd()
vim.opt.runtimepath:prepend(plugin)
vim.o.swapfile = false
vim.o.hidden = true
local bufferite = require("bufferite")
local dir ---@type string fresh for every test, data included

local DWELL = 20
local function settle()
  vim.wait(DWELL * 3)
end
local function edit(name)
  vim.cmd.edit(dir .. "/" .. name)
end
local function visit(name)
  edit(name)
  settle()
end
local function names()
  return vim.tbl_map(function(e)
    return vim.fs.basename(e.file) .. "=" .. e.score
  end, bufferite.list())
end

local failed = 0
local function test(name, fn, opts)
  vim.cmd("silent! %bwipeout!")
  dir = vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname())) .. "/" .. name:gsub("%W", "-")
  vim.fn.mkdir(dir, "p")
  for _, file in ipairs({ "a", "b", "c" }) do
    vim.fn.writefile({}, dir .. "/" .. file)
  end
  vim.cmd.cd(dir)
  vim.env.XDG_DATA_HOME = dir .. "/data"
  bufferite.setup(vim.tbl_extend("force", { dwell_ms = DWELL }, opts or {}))
  settle()
  local ok, err = pcall(fn)
  failed = failed + (ok and 0 or 1)
  vim.cmd.cd("/")
  vim.fn.delete(dir, "rf")
  io.write((ok and "ok   " or "FAIL ") .. name .. (ok and "" or "\n     " .. tostring(err)) .. "\n")
end
local function eq(want, got)
  assert(vim.deep_equal(want, got), "want " .. vim.inspect(want) .. " got " .. vim.inspect(got))
end

test("ranks by visits, then recency", function()
  for _, n in ipairs({ "a", "b", "a", "c" }) do
    visit(n)
  end
  eq({ "a=2", "c=1", "b=1" }, names())
end)

test("ignores buffers you only pass through", function()
  visit("a")
  edit("b")
  visit("c")
  eq({ "c=1", "a=1" }, names())
end)

test("does not recount a file after a popup", function()
  visit("a")
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_open_win(buf, true, { relative = "editor", row = 1, col = 1, width = 5, height = 1 })
  settle()
  vim.api.nvim_win_close(0, true)
  settle()
  eq({ "a=1" }, names())
end)

test("counts saves", function()
  visit("a")
  vim.cmd("silent write")
  eq({ "a=2" }, names())
end)

test("count_saves can be turned off", function()
  visit("a")
  vim.cmd("silent write")
  eq({ "a=1" }, names())
end, { count_saves = false })

test("respects the limit", function()
  for i = 1, 12 do
    visit("f" .. i)
  end
  eq(10, #bufferite.list())
end)

test("closed files stay on the list, deleted ones do not", function()
  visit("a")
  visit("b")
  vim.cmd.bwipeout(dir .. "/a")
  eq({ "b=1", "a=1" }, names())
  vim.fn.delete(dir .. "/a")
  eq({ "b=1" }, names())
end)

test("dropped buffers stay open and start again from zero", function()
  visit("a")
  visit("b")
  visit("a")
  local buf = vim.api.nvim_get_current_buf()
  bufferite.drop()
  eq({ "b=1" }, names())
  eq(true, vim.bo[buf].buflisted)
  visit("b")
  visit("a")
  eq({ "b=2", "a=1" }, vim.fn.sort(names(), function(x, y)
    return x < y and 1 or -1
  end))
end)

test("reset empties the list and keeps buffers open", function()
  visit("a")
  visit("b")
  local buf = vim.api.nvim_get_current_buf()
  bufferite.reset()
  settle()
  eq({}, names())
  eq(true, vim.bo[buf].buflisted)
  visit("a")
  visit("b")
  eq({ "b=1", "a=1" }, names())
end)

local function repos()
  for _, repo in ipairs({ "one", "one-more" }) do
    vim.fn.mkdir(dir .. "/" .. repo .. "/.git", "p")
    vim.fn.mkdir(dir .. "/" .. repo .. "/sub", "p")
    vim.fn.writefile({}, dir .. "/" .. repo .. "/x")
    vim.fn.writefile({}, dir .. "/" .. repo .. "/sub/y")
  end
end

test("follows the repository of the open file", function()
  repos()
  visit("one/x")
  visit("one-more/sub/y")
  eq({ "y=1" }, names())
  visit("one/sub/y")
  eq({ "y=1", "x=1" }, names())
  visit("a")
  eq({ "a=1" }, names())
end)

test("uses the working directory if no repository file is open", function()
  repos()
  visit("one/x")
  vim.cmd.cd(dir .. "/one")
  vim.cmd.enew()
  eq({ "x=1" }, names())
  visit("../a")
  eq({ "x=1" }, names())
end)

test("reset leaves other repositories alone", function()
  repos()
  visit("one/x")
  visit("one-more/x")
  bufferite.reset()
  eq({}, names())
  edit("one/x")
  eq({ "x=1" }, names())
end)

test("scope can be a single list", function()
  repos()
  visit("one/x")
  visit("one-more/sub/y")
  eq({ "y=1", "x=1" }, names())
end, { scope = "all" })

local script = [[
  vim.opt.runtimepath:prepend(%q)
  vim.o.swapfile = false
  require("bufferite").setup({ dwell_ms = 20, persist = %s })
  vim.cmd.edit(%q)
  vim.wait(80)
]]
---Use a file in another Neovim that exits afterwards.
local function elsewhere(file, persist)
  local lua = dir .. "/child.lua"
  vim.fn.writefile(vim.split(script:format(plugin, tostring(persist), dir .. "/" .. file), "\n"), lua)
  local res = vim.system({ vim.v.progpath, "--clean", "--headless", "-l", lua }):wait()
  assert(res.code == 0, res.stderr)
end

test("keeps the lists when Neovim exits", function()
  repos()
  elsewhere("one/x", true)
  elsewhere("one/x", true)
  elsewhere("one-more/x", true)
  vim.cmd.cd(dir .. "/one")
  eq({ "x=2" }, names())
end)

test("adds up with another running Neovim", function()
  visit("a")
  elsewhere("a", true)
  visit("b")
  eq({ "a=2", "b=1" }, names())
end)

test("writes nothing without persist", function()
  visit("a")
  elsewhere("b", false)
  eq({ "a=1" }, names())
  eq(nil, vim.uv.fs_stat(dir .. "/data/nvim/bufferite"))
end, { persist = false })

local function age(days)
  local file = vim.fn.glob(dir .. "/data/nvim/bufferite/*.json")
  local data = vim.json.decode(table.concat(vim.fn.readfile(file)))
  for _, record in pairs(data.files) do
    record.time = record.time - days * 86400
  end
  vim.fn.writefile({ vim.json.encode(data) }, file)
end

test("scores fade over time", function()
  visit("a")
  vim.cmd("silent write")
  age(14)
  eq({ "a=0.5" }, names())
  visit("b")
  eq({ "b=1", "a=0.5" }, names())
end)

test("fading can be turned off", function()
  visit("a")
  age(100)
  eq({ "a=1" }, names())
end, { half_life_days = false })

test("survives a broken file", function()
  visit("a")
  vim.fn.writefile({ "{ nope" }, vim.fn.glob(dir .. "/data/nvim/bufferite/*.json"))
  eq({}, names())
  visit("b")
  eq({ "b=1" }, names())
end)

test("ignores commit messages and urls", function()
  repos()
  visit("one/.git/COMMIT_EDITMSG")
  vim.api.nvim_buf_set_name(vim.api.nvim_create_buf(true, false), "oil:///tmp/x")
  vim.cmd.buffer("oil:")
  settle()
  vim.cmd.cd(dir .. "/one")
  eq({}, names())
end)

test("ignores unnamed and help buffers", function()
  vim.cmd.enew()
  settle()
  vim.cmd.help()
  settle()
  eq({}, names())
  vim.cmd.helpclose()
end)

test("falls back to vim.ui.select", function()
  visit("a")
  visit("b")
  visit("a")
  visit("c")
  local original = vim.ui.select
  vim.ui.select = function(items, _, done)
    done(items[1])
  end
  bufferite.open()
  vim.ui.select = original
  eq("a", vim.fn.expand("%:t"))
end)

test("maps the default key", function()
  eq("Bufferite (most used files)", vim.fn.maparg("<leader>;", "n", false, true).desc)
end)

vim.cmd(failed > 0 and "cquit 1" or "qall!")
