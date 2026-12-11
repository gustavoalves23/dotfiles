return {
  'nvim-treesitter/nvim-treesitter',
  branch = 'main',
  cmd = { 'TSInstall', 'TSUpdate', 'TSUninstall', 'TSLog' },
  dependencies = {
    { 'nvim-treesitter/nvim-treesitter-textobjects', branch = 'main', lazy = true },
  },
  build = ':TSUpdate',
}
