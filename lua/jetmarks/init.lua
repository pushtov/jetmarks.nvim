local M = {}

local ns = vim.api.nvim_create_namespace('jetmarks')

local config = {
  mappings = {
    toggle = 'm',
    jump = 'g',
    list = '<leader>mm',
  },
  sign_hl = 'DiagnosticWarn',
}

local function project_root()
  return vim.fs.normalize(vim.fn.getcwd())
end

local function hash(root)
  return vim.fn.sha256(root)
end

local function store_path(root)
  local dir = vim.fn.stdpath('data') .. '/jetmarks'
  vim.fn.mkdir(dir, 'p')
  return dir .. '/' .. hash(root) .. '.json'
end

local function read_file_json(path)
  if vim.fn.filereadable(path) == 0 then
    return nil
  end
  local ok, decoded = pcall(vim.json.decode, table.concat(vim.fn.readfile(path), '\n'))
  if not ok or type(decoded) ~= 'table' then
    return {}
  end
  return decoded
end

local function read_slots(root)
  local slots = read_file_json(store_path(root))
  if slots then
    return slots
  end
  return read_file_json(vim.fn.stdpath('data') .. '/digit-bookmarks/' .. hash(root) .. '.json') or {}
end

local function write_slots(root, slots)
  vim.fn.writefile({ vim.json.encode(slots) }, store_path(root))
end

local function current_file()
  if vim.bo.buftype ~= '' then
    return nil
  end
  local name = vim.api.nvim_buf_get_name(0)
  if name == '' then
    return nil
  end
  return vim.fs.normalize(name)
end

local function redraw()
  local slots = read_slots(project_root())
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == '' then
      vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= '' then
        name = vim.fs.normalize(name)
        for n = 0, 9 do
          local slot = slots[tostring(n)]
          if slot and slot.file == name then
            vim.api.nvim_buf_set_extmark(buf, ns, slot.line - 1, 0, {
              sign_text = tostring(n),
              sign_hl_group = config.sign_hl,
              priority = 1000,
            })
          end
        end
      end
    end
  end
end

local function toggle(n)
  local file = current_file()
  if not file then
    return
  end
  local cursor = vim.api.nvim_win_get_cursor(0)
  local root = project_root()
  local slots = read_slots(root)
  local key = tostring(n)
  local slot = slots[key]
  if slot and slot.file == file and slot.line == cursor[1] then
    slots[key] = nil
  else
    for other = 0, 9 do
      local other_slot = slots[tostring(other)]
      if other_slot and other_slot.file == file and other_slot.line == cursor[1] then
        slots[tostring(other)] = nil
      end
    end
    slots[key] = { file = file, line = cursor[1], col = cursor[2] }
  end
  write_slots(root, slots)
  redraw()
end

local function remember()
  vim.cmd("normal! m'")
  local from = { vim.fn.bufnr('%'), vim.fn.line('.'), vim.fn.col('.'), 0 }
  vim.fn.settagstack(vim.fn.win_getid(), { items = { { tagname = 'digit', from = from } } }, 't')
end

local function jump(n)
  local slot = read_slots(project_root())[tostring(n)]
  if not slot then
    vim.notify('Bookmark ' .. n .. ' is empty')
    return
  end
  remember()
  if vim.fs.normalize(vim.api.nvim_buf_get_name(0)) ~= slot.file then
    vim.cmd('edit ' .. vim.fn.fnameescape(slot.file))
  end
  vim.cmd('normal! ' .. slot.line .. 'G')
  pcall(vim.api.nvim_win_set_cursor, 0, { slot.line, slot.col })
end

local function list()
  local slots = read_slots(project_root())
  local results = {}
  for n = 0, 9 do
    local slot = slots[tostring(n)]
    if slot then
      local line = ''
      if vim.fn.filereadable(slot.file) == 1 then
        line = vim.fn.readfile(slot.file, '', slot.line)[slot.line] or ''
      end
      results[#results + 1] = {
        n = n,
        filename = slot.file,
        lnum = slot.line,
        col = (slot.col or 0) + 1,
        text = vim.trim(line),
      }
    end
  end
  if #results == 0 then
    vim.notify('No bookmarks')
    return
  end
  local ok, pickers = pcall(require, 'telescope.pickers')
  if not ok then
    vim.notify('Telescope is not installed')
    return
  end
  local finders = require 'telescope.finders'
  local conf = require('telescope.config').values
  local actions = require 'telescope.actions'
  local action_state = require 'telescope.actions.state'
  pickers.new({}, {
    prompt_title = 'Bookmarks',
    finder = finders.new_table {
      results = results,
      entry_maker = function(item)
        return {
          value = item,
          display = string.format('%d  %s:%d  %s', item.n, vim.fn.fnamemodify(item.filename, ':.'), item.lnum, item.text),
          ordinal = item.n .. ' ' .. item.filename .. ' ' .. item.text,
          filename = item.filename,
          lnum = item.lnum,
          col = item.col,
        }
      end,
    },
    sorter = conf.generic_sorter {},
    previewer = conf.qflist_previewer {},
    attach_mappings = function(prompt_bufnr)
      actions.select_default:replace(function()
        local entry = action_state.get_selected_entry()
        actions.close(prompt_bufnr)
        if entry then
          jump(entry.value.n)
        end
      end)
      return true
    end,
  }):find()
end

local function register_which_key()
  local ok, wk = pcall(require, 'which-key')
  if not ok then
    return
  end
  local spec = {}
  if config.mappings.list then
    spec[#spec + 1] = { config.mappings.list, list, desc = 'Bookmark list' }
  end
  for n = 0, 9 do
    local digit = n
    spec[#spec + 1] = {
      config.mappings.jump .. digit,
      function()
        jump(digit)
      end,
      desc = 'Jump to bookmark ' .. digit,
    }
  end
  wk.add(spec)
end

function M.setup(opts)
  config = vim.tbl_deep_extend('force', config, opts or {})
  local group = vim.api.nvim_create_augroup('jetmarks', { clear = true })
  vim.api.nvim_create_autocmd({ 'BufRead', 'BufEnter' }, {
    group = group,
    callback = redraw,
  })
  vim.api.nvim_create_autocmd('VimEnter', {
    group = group,
    callback = register_which_key,
  })
  for n = 0, 9 do
    vim.keymap.set('n', config.mappings.toggle .. n, function()
      toggle(n)
    end, { desc = 'Toggle digit bookmark ' .. n, nowait = true })
    vim.keymap.set('n', config.mappings.jump .. n, function()
      jump(n)
    end, { desc = 'Jump to digit bookmark ' .. n, nowait = true })
  end
  if config.mappings.list then
    vim.keymap.set('n', config.mappings.list, list, { desc = 'Bookmark list' })
  end
  if vim.v.vim_did_enter == 1 then
    register_which_key()
  end
  redraw()
end

return M
