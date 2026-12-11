-- Use treesitter to automatically close and rename html tags
return {
  'windwp/nvim-ts-autotag',
  ft = {
    'html',
    'javascript',
    'typescript',
    'javascriptreact',
    'typescriptreact',
    'svelte',
    'vue',
    'tsx',
    'jsx',
    'xml',
    'markdown',
    'handlebars',
  },
  opts = {},
}
