return {
  'stevearc/oil.nvim',
  cmd = 'Oil',
  init = function()
    if vim.fn.argc(-1) > 0 then
      for i = 0, vim.fn.argc(-1) - 1 do
        local stat = vim.uv.fs_stat(vim.fn.argv(i))
        if stat and stat.type == 'directory' then
          require('lazy').load { plugins = { 'oil.nvim' } }
          break
        end
      end
    end
  end,
  opts = {
    default_file_explorer = true,
    skip_confirm_for_simple_edits = true,
    view_options = {
      show_hidden = true,
    },
    keymaps = {
      ['<C-h>'] = false,
      ['<C-l>'] = false,
      ['<C-c>'] = 'actions.select_split',
      ['<C-r>'] = 'actions.refresh',
    },
  },
}
