if not vim.env.KITTY_LISTEN_ON then
  return
end

local my_id = vim.env.KITTY_WINDOW_ID

local function remove_padding()
  local args = { 'kitten', '@', 'set-spacing' }
  if my_id then
    vim.list_extend(args, { '--match', 'id:' .. my_id })
  end
  table.insert(args, 'padding=0')
  vim.system(args)
end

local function reset_padding()
  local args = { 'kitten', '@', 'set-spacing' }
  if my_id then
    vim.list_extend(args, { '--match', 'id:' .. my_id })
  end
  table.insert(args, 'padding=default')
  vim.system(args):wait(500)
end

local _kitty_au = vim.api.nvim_create_augroup('kitty_padding_au', {
  clear = true,
})

vim.api.nvim_create_user_command('Padding', remove_padding, {})
vim.api.nvim_create_user_command('Reset', reset_padding, {})

vim.api.nvim_create_autocmd('VimEnter', {
  group = _kitty_au,
  callback = function()
    vim.schedule(function()
      pcall(remove_padding)
    end)
  end,
  once = true,
})

vim.api.nvim_create_autocmd('VimLeavePre', {
  group = _kitty_au,
  callback = function()
    pcall(reset_padding)
  end,
  once = true,
})
