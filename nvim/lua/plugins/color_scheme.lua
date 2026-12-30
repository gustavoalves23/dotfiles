return {
  {
    'datsfilipe/vesper.nvim',
    priority = 1000,
    opts = {
      transparent = false,
      italics = {
        comments = true,
        keywords = false,
        functions = false,
        strings = false,
        variables = false,
      },
      -- Nudge bg by 1 step from Kitty's #101010 so Kitty keeps Neovim panes opaque
      palette_overrides = {
        bg = '#101011',
      },
    },
  },
  -- {
  --   'folke/tokyonight.nvim',
  --   priority = 1000,
  --   opts = {
  --     style = 'night',
  --   },
  -- },
}
