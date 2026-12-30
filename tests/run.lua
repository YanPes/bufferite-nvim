-- Run with: make test
vim.opt.runtimepath:prepend(vim.fn.getcwd())
vim.o.swapfile = false
vim.o.hidden = true
local bufferite = require("bufferite")
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.cmd.cd(dir)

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
    return vim.fs.basename(vim.api.nvim_buf_get_name(e.buf)) .. "=" .. e.score
  end, bufferite.list())
end

local failed = 0
local function test(name, fn, opts)
  vim.cmd("silent! %bwipeout!")
  bufferite.setup(vim.tbl_extend("force", { dwell_ms = DWELL }, opts or {}))
  bufferite.reset()
  settle()
  local ok, err = pcall(fn)
  failed = failed + (ok and 0 or 1)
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

test("closed buffers leave the list and get their score back", function()
  visit("a")
  visit("b")
  vim.cmd.bdelete(dir .. "/a")
  eq({ "b=1" }, names())
  visit("a")
  eq({ "a=2", "b=1" }, names())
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

local function in_repos(fn)
  local cwd = vim.fn.getcwd()
  for _, repo in ipairs({ "one", "one-more" }) do
    vim.fn.mkdir(dir .. "/" .. repo .. "/.git", "p")
    vim.fn.mkdir(dir .. "/" .. repo .. "/sub", "p")
  end
  local ok, err = pcall(fn)
  vim.cmd.cd(cwd)
  assert(ok, err)
end

test("lists only files of the current repository", function()
  in_repos(function()
    visit("one/a")
    visit("one-more/b")
    visit("one/new-file")
    vim.cmd.cd(dir .. "/one/sub")
    eq({ "new-file=1", "a=1" }, names())
    vim.cmd.cd(dir .. "/one-more")
    eq({ "b=1" }, names())
    vim.cmd.cd(dir)
    eq(3, #names())
  end)
end)

test("reset leaves other repositories alone", function()
  in_repos(function()
    visit("one/a")
    visit("one-more/b")
    vim.cmd.cd(dir .. "/one")
    bufferite.reset()
    eq({}, names())
    vim.cmd.cd(dir .. "/one-more")
    eq({ "b=1" }, names())
  end)
end)

test("scope can cover the whole session", function()
  in_repos(function()
    visit("one/a")
    visit("one-more/b")
    vim.cmd.cd(dir .. "/one")
    eq({ "b=1", "a=1" }, names())
  end)
end, { scope = "session" })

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
  eq("Bufferite (most used buffers)", vim.fn.maparg("<leader>;", "n", false, true).desc)
end)

vim.cmd.cd("/")
vim.fn.delete(dir, "rf")
vim.cmd(failed > 0 and "cquit 1" or "qall!")
