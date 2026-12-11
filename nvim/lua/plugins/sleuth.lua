-- Automagically set the 'shiftwidth' and 'expandtab' options based on the context of the file and project
return {
  'tpope/vim-sleuth',
  event = { 'BufReadPre', 'BufNewFile' },
}
