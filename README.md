# bufferite-nvim

Buffer + favorite. Like harpoon, but you never mark anything: the 10 files you use most rank themselves. Every repository has its own list, and the lists are still there when you reopen Neovim.

## Why

I love two things for getting around in Neovim: the recent buffers list in LazyVim and [harpoon](https://github.com/ThePrimeagen/harpoon) by ThePrimeagen.

After using harpoon for a long time, I realized that adding and dropping buffers is tedious. I tend to just forget to do it.

With bufferite I want to combine both tools in one plugin and make my life easier when navigating my codebases.

## Usage

Press `<leader>;` to open the list. It sits next to LazyVim's `<leader>,` (recent buffers) and uses the same picker.

| Key | Action |
| --- | --- |
| `j` / `k` | Move down and up |
| `<CR>` | Open the selected file |
| `1` to `9`, `0` for the tenth | Jump straight to that rank while the prompt is empty |
| `d` | Drop the file from the list, it stays open |
| `D` | Clear the list of this repository, all files stay open |
| `<C-x>` | Close the file, it stays on the list |
| `/` or `i` | Search the list |

So `<leader>;1` takes you to your most used file. Once you have started typing a search, digits are typed as usual. Press `<Esc>` to leave the search field and get `j`, `k` and `d` back.

If you are already in the top file, the cursor starts on the second one.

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

A file gets one point when you switch to it and stay for at least a second, and one point per save. Ties go to the file used most recently.

- Scores halve for every 7 days a file is not used, so old favorites make room for new ones.
- Only named, listed files count, so no terminals, explorers, help pages or commit messages.
- Files you have closed stay on the list. Deleted files disappear from it.
- Dropping a file or clearing the list resets scores to zero. A file returns to the list the next time you switch to it or save it.

## Which list you see

The list belongs to the Git repository of the file you are in. Open a file from another repository and `<leader>;` shows that repository's list, no `:cd` needed.

In a terminal, on the dashboard or in a file outside any repository, the working directory decides. If that is not in a repository either, you get one shared list for all files without a repository.

Scores are stored as one JSON file per repository in `stdpath("data")/bufferite`, usually `~/.local/share/nvim/bufferite`. They contain file paths, never file contents. Several Neovim instances can use the same repository at once.

## Options

These are the defaults:

```lua
opts = {
  key = "<leader>;",  -- false to define your own mapping
  scope = "repo",     -- "all" for one list across all repositories
  persist = true,     -- keep the lists when Neovim exits
  half_life_days = 7, -- scores halve after this many days, false to never fade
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
