---@diagnostic disable: missing-fields

local langs_utils = require 'langs.utils'
local langs = require 'langs'

-- Prepend Mason bin dir directly without loading 70+ mason-core/registry modules on startup.
local mason_bin = vim.fn.stdpath 'data' .. '/mason/bin'
if not (vim.env.PATH or ''):find(mason_bin, 1, true) then
  vim.env.PATH = mason_bin .. ':' .. (vim.env.PATH or '')
end

-- Default server filetypes matching nvim-lspconfig so lsp/*.lua files are not read at startup.
local default_server_filetypes = {
  cssls = { 'css', 'scss', 'less' },
  cssmodules_ls = { 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' },
  eslint = { 'javascript', 'javascriptreact', 'typescript', 'typescriptreact', 'vue', 'svelte', 'astro', 'htmlangular' },
  html = { 'html' },
  jsonls = { 'json', 'jsonc' },
  lua_ls = { 'lua' },
  pyright = { 'python' },
  rust_analyzer = { 'rust' },
  somesass_ls = { 'scss', 'sass' },
  svelte = { 'svelte' },
  tailwindcss = {
    'aspnetcorerazor', 'astro', 'astro-markdown', 'blade', 'clojure', 'django-html', 'htmldjango',
    'edge', 'eelixir', 'elixir', 'ejs', 'erb', 'eruby', 'gohtml', 'gohtmltmpl', 'haml', 'handlebars',
    'hbs', 'html', 'htmlangular', 'html-eex', 'heex', 'jade', 'leaf', 'liquid', 'markdown', 'mdx',
    'mustache', 'njk', 'nunjucks', 'php', 'razor', 'slim', 'twig', 'css', 'less', 'postcss', 'sass',
    'scss', 'stylus', 'sugarss', 'javascript', 'javascriptreact', 'reason', 'rescript', 'typescript',
    'typescriptreact', 'vue', 'svelte', 'templ',
  },
  vtsls = { 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' },
  yamlls = { 'yaml', 'yaml.docker-compose', 'yaml.gitlab', 'yaml.helm-values' },
}

local expected_server_bins = {
  cssls = 'vscode-css-language-server',
  cssmodules_ls = 'cssmodules-language-server',
  eslint = 'vscode-eslint-language-server',
  html = 'vscode-html-language-server',
  jsonls = 'vscode-json-language-server',
  lua_ls = 'lua-language-server',
  pyright = 'pyright-langserver',
  rust_analyzer = 'rust-analyzer',
  somesass_ls = 'some-sass-language-server',
  svelte = 'svelteserver',
  tailwindcss = 'tailwindcss-language-server',
  vtsls = 'vtsls',
  yamlls = 'yaml-language-server',
}

-- Static completion capabilities matching blink.cmp so opening a buffer does not force-load
-- blink.cmp + LuaSnip + jsregexp.so + friendly-snippets before InsertEnter.
local blink_completion_capabilities = {
  textDocument = {
    completion = {
      completionItem = {
        snippetSupport = true,
        commitCharactersSupport = false,
        documentationFormat = { 'markdown', 'plaintext' },
        deprecatedSupport = true,
        preselectSupport = false,
        tagSupport = { valueSet = { 1 } },
        insertReplaceSupport = true,
        resolveSupport = {
          properties = { 'documentation', 'detail', 'additionalTextEdits', 'command', 'data' },
        },
        insertTextModeSupport = { valueSet = { 1 } },
        labelDetailsSupport = true,
      },
      completionList = {
        itemDefaults = { 'commitCharacters', 'editRange', 'insertTextFormat', 'insertTextMode', 'data' },
      },
      contextSupport = true,
      insertTextMode = 1,
    },
  },
}

local function get_lsp_capabilities(extra)
  local base = vim.lsp.protocol.make_client_capabilities()
  if package.loaded['blink.cmp'] then
    base = require('blink.cmp').get_lsp_capabilities(base)
  else
    base = vim.tbl_deep_extend('force', base, blink_completion_capabilities)
  end
  return vim.tbl_deep_extend('keep', base, extra or {})
end

local mason_packages = {}
local servers = {}
-- Names optionally suffixed with `@version`, used only for mason's `ensure_installed`.
local ensure_installed = {}
local servers_by_ft = {}
local hooks_by_ft = {}

for _, lang in pairs(langs) do
  vim.list_extend(mason_packages, lang.mason_packages or {})

  if lang.language and lang.language.servers then
    for server_name, server_config in pairs(lang.language.servers) do
      servers[server_name] = server_config
      if server_config.version then
        table.insert(ensure_installed, server_name .. '@' .. server_config.version)
      else
        table.insert(ensure_installed, server_name)
      end

      local fts = server_config.filetypes or default_server_filetypes[server_name] or lang.filetypes or {}
      for _, ft in ipairs(fts) do
        servers_by_ft[ft] = servers_by_ft[ft] or {}
        table.insert(servers_by_ft[ft], server_name)
      end
    end
  end

  if lang.lsp_hook then
    for _, ft in ipairs(lang.lsp_hook.filetypes or {}) do
      hooks_by_ft[ft] = hooks_by_ft[ft] or {}
      table.insert(hooks_by_ft[ft], lang.lsp_hook)
    end
  end
end

-- Fast O(1) stat check: only load mason + mason-lspconfig at startup if a binary/package is missing.
local function has_missing_binaries()
  local packages_dir = vim.fn.stdpath 'data' .. '/mason/packages/'
  for _, pkg_name in ipairs(mason_packages) do
    if not vim.uv.fs_stat(packages_dir .. pkg_name) then
      return true
    end
  end
  for server_name, _ in pairs(servers) do
    local bin = expected_server_bins[server_name]
    if bin and not vim.uv.fs_stat(mason_bin .. '/' .. bin) then
      return true
    end
  end
  return false
end

if has_missing_binaries() then
  vim.schedule(function()
    require('lazy').load { plugins = { 'mason.nvim', 'mason-lspconfig.nvim' } }
    local registry = require 'mason-registry'
    local function install_missing_mason_packages()
      for _, name in ipairs(mason_packages) do
        local ok, pkg = pcall(registry.get_package, name)
        if ok and not pkg:is_installed() and not pkg:is_installing() then
          pkg:install()
        end
      end
    end
    registry.refresh(install_missing_mason_packages)
    require('mason-lspconfig').setup {
      ensure_installed = ensure_installed,
      automatic_enable = false,
    }
  end)
end

local lspconfig_loaded = false
local configured_servers = {}
local executed_hooks = {}

local function activate_for_filetype(ft)
  local ft_servers = servers_by_ft[ft]
  local ft_hooks = hooks_by_ft[ft]
  if not ft_servers and not ft_hooks then
    return
  end

  if not lspconfig_loaded then
    lspconfig_loaded = true
    require('lazy').load { plugins = { 'nvim-lspconfig' } }
  end

  if ft_servers then
    local to_enable = {}
    for _, server_name in ipairs(ft_servers) do
      if not configured_servers[server_name] then
        configured_servers[server_name] = true
        local server_config = servers[server_name] or {}
        local default_on_attach = (vim.lsp.config[server_name] or {}).on_attach

        vim.lsp.config(server_name, {
          capabilities = get_lsp_capabilities(server_config.capabilities),
          on_attach = function(client, bufnr)
            if default_on_attach then
              default_on_attach(client, bufnr)
            end
            langs_utils.on_attach(client, bufnr)
            if server_config.on_attach then
              server_config.on_attach(client, bufnr)
            end
          end,
          settings = server_config.settings,
          filetypes = server_config.filetypes,
          init_options = server_config.init_options,
          on_init = server_config.on_init,
          handlers = server_config.handlers,
        })
        table.insert(to_enable, server_name)
      end
    end

    if #to_enable > 0 then
      vim.lsp.enable(to_enable)
      if package.loaded['lazydev.integrations.lspconfig'] then
        require('lazydev.integrations.lspconfig').setup()
      end
      if vim.v.vim_did_enter == 0 and vim.fn.did_filetype() == 0 then
        vim.cmd.doautoall 'nvim.lsp.enable FileType'
      end
    end
  end

  if ft_hooks then
    for _, hook in ipairs(ft_hooks) do
      if not executed_hooks[hook] then
        executed_hooks[hook] = true
        hook.setup()
      end
    end
  end
end

vim.api.nvim_create_autocmd('FileType', {
  group = vim.api.nvim_create_augroup('LazyLspSetup', { clear = true }),
  callback = function(args)
    local ft = args.match
    if servers_by_ft[ft] or hooks_by_ft[ft] then
      vim.schedule(function()
        activate_for_filetype(ft)
      end)
    end
  end,
})

for _, buf in ipairs(vim.api.nvim_list_bufs()) do
  if vim.api.nvim_buf_is_loaded(buf) then
    local ft = vim.bo[buf].filetype
    if servers_by_ft[ft] or hooks_by_ft[ft] then
      vim.schedule(function()
        activate_for_filetype(ft)
      end)
    end
  end
end
