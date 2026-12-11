# jetmarks.nvim

JetBrains-like numbered bookmarks. One digit is one place in the current project. Jump between those places, or open the list in Telescope.

## Install

```lua
{
  'pushtov/jetmarks.nvim',
  dependencies = { 'nvim-telescope/telescope.nvim' },
  config = function()
    require('jetmarks').setup()
  end,
}
```

Call `setup` after `'mapleader'` is set. Telescope is only needed for the list.

## Keys

| Keys | Action |
| --- | --- |
| `m` then `0`–`9` | Set that digit on the current line, or clear it if it is already there |
| `g` then `0`–`9` | Jump to that digit |
| `<leader>mm` | Open the list. Enter jumps |

A new digit on a line replaces the digit that was already on that line. Digits belong to the project you opened, not to one file. Another project has its own digits.

## Options

```lua
require('jetmarks').setup({
  mappings = {
    toggle = 'm',
    jump = 'g',
    list = '<leader>mm',
  },
  sign_hl = 'DiagnosticWarn',
})
```

Bookmarks are stored under Neovim's data directory, one file per project.
