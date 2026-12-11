-- LSP loading indicator
return {
  'j-hui/fidget.nvim',
  event = 'LspAttach',
  opts = {
    progress = {
      display = {
        done_icon = '󰄬',
      },
    },
    notification = {
      window = {
        align = 'top',
      },
    },
  },
}
