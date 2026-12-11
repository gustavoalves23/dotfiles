if vim.loader then
  vim.loader.enable()
end

-- Initialize lazy.nvim and load the plugins
require 'bootstrap'

-- Define settings and keymaps for nvim and plugins
require 'settings'

-- Configure language specific definitions and capabilities
require 'langs.syntax_highlight'
require 'langs.language_server'

-- Configure custom styles
require 'styles'

-- Configure custom automations
require 'automation'
