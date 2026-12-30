# bufferite-nvim

Buffer + favorite. Like harpoon, but you never mark anything: the 10 buffers you use most rank themselves, separately for each repository.

## Usage

Press `<leader>;` to open the list. It sits next to LazyVim's `<leader>,` (recent buffers) and uses the same picker.

| Key | Action |
| --- | --- |
| `j` / `k` | Move down and up |
| `<CR>` | Open the selected buffer |
| `1` to `9`, `0` for the tenth | Jump straight to that rank while the prompt is empty |
| `d` | Drop the buffer from the list, the file stays open |
| `D` | Clear the list of this repository, all files stay open |
| `<C-x>` | Close the buffer |
| `/` or `i` | Search the list |

So `<leader>;1` takes you to your most used file. Once you have started typing a search, digits are typed as usual. Press `<Esc>` to leave the search field and get `j`, `k` and `d` back.

If you are already in the top buffer, the cursor starts on the second one.

## Install

With lazy.nvim or LazyVim, in `~/.config/nvim/lua/plugins/bufferite.lua`:

```lua
return {
  "YanPes/bufferite-nvim",
  event = "VeryLazy",
  opts = {},
}
```

Load it with `event`, not with `keys`. It has to run in the background to count.

[snacks.nvim](https://github.com/folke/snacks.nvim) provides the picker. Without it, bufferite falls back to `vim.ui.select`, where the keys above don't apply.

## How ranking works

A buffer gets one point when you switch to it and stay for at least a second, and one point per save. Ties go to the buffer used most recently.

- The list shows files from the Git repository of your working directory (`:pwd`). Use `:cd` to switch to another repository and its list. Outside a repository, all files are listed.
- Files from elsewhere, such as a dependency you jumped into, are counted but not shown.
- Only named, listed files count, so no terminals, explorers or help pages.
- Closing a buffer removes it from the list. Reopen it and it gets its score back, unless it was wiped out.
- Dropping a buffer or clearing the list resets scores to zero. A buffer returns to the list the next time you switch to it or save it.
- Counts start fresh with every Neovim session.

## Options

These are the defaults:

```lua
opts = {
  key = "<leader>;",  -- false to define your own mapping
  scope = "repo",     -- "session" for one list across all repositories
  limit = 10,
  dwell_ms = 1000,    -- time in a buffer before it counts as a visit
  count_saves = true, -- turn off if you use an autosave plugin
  picker = {},        -- extra snacks picker options, e.g. { layout = "select" }
}
```

`:Bufferite` opens the list too. From Lua: `require("bufferite").open()`, `.list()`, `.drop()` and `.reset()`.

## Tests

```sh
make test
```
