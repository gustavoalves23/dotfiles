-- extends telescope to some other UIs
return {
  'nvim-telescope/telescope-ui-select.nvim',
  lazy = true,
  init = function()
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.ui.select = function(...)
      require('lazy').load { plugins = { 'telescope-ui-select.nvim' } }
      return vim.ui.select(...)
    end
  end,
  config = function()
    require('telescope').setup {
      extensions = {
        ['ui-select'] = {
          require('telescope.themes').get_dropdown {},
        },
      },
    }
    require('telescope').load_extension 'ui-select'
  end,
}
