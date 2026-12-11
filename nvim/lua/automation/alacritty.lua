local _is_tmux = vim.env.TMUX ~= nil

local _bin = nil
local function _resolve_bin()
  if _bin then
    return _bin
  end
  local user_app_bin = vim.fn.expand '~/Applications/Alacritty.app/Contents/MacOS/alacritty'
  local sys_app_bin = '/Applications/Alacritty.app/Contents/MacOS/alacritty'
  if vim.uv.fs_stat(user_app_bin) then
    _bin = user_app_bin
  elseif vim.uv.fs_stat(sys_app_bin) then
    _bin = sys_app_bin
  elseif vim.fn.executable 'alacritty' == 1 then
    _bin = 'alacritty'
  else
    _bin = user_app_bin
  end
  return _bin
end

local _cached_vars = nil

local function _parse_tmux_env(stdout)
  local socket, window_id = '', ''
  for line in (stdout or ''):gmatch '[^\r\n]+' do
    local k, v = line:match '^([^=]+)=(.*)$'
    if k == 'ALACRITTY_SOCKET' then
      socket = v
    elseif k == 'ALACRITTY_WINDOW_ID' then
      window_id = v
    end
  end
  return { socket, window_id }
end

local function _get_vars_async(cb)
  if _cached_vars then
    return cb(_cached_vars)
  end
  if not _is_tmux then
    _cached_vars = { vim.env.ALACRITTY_SOCKET, vim.env.ALACRITTY_WINDOW_ID }
    return cb(_cached_vars)
  end
  vim.system({ 'tmux', 'show-environment' }, { text = true }, function(res)
    _cached_vars = _parse_tmux_env(res.stdout)
    vim.schedule(function()
      cb(_cached_vars)
    end)
  end)
end

local function _get_vars_sync()
  if _cached_vars then
    return _cached_vars
  end
  if not _is_tmux then
    _cached_vars = { vim.env.ALACRITTY_SOCKET, vim.env.ALACRITTY_WINDOW_ID }
    return _cached_vars
  end
  local res = vim.system({ 'tmux', 'show-environment' }, { text = true }):wait(1000)
  _cached_vars = _parse_tmux_env(res.stdout)
  return _cached_vars
end

-- Pure-Lua replacement for tmux_nvim_sessions.sh (avoids /bin/sh, tr, awk subprocess scans).
local function _other_tmux_nvim_panes(self_pid)
  local panes_res = vim.system({ 'tmux', 'list-panes', '-s', '-F', '#{pane_pid}' }, { text = true }):wait(1000)
  if panes_res.code ~= 0 then
    return 0
  end
  local pane_pids = {}
  for p in (panes_res.stdout or ''):gmatch '%d+' do
    pane_pids[tonumber(p)] = true
  end

  local ps_res = vim.system({ 'ps', '-axo', 'pid=,ppid=,comm=' }, { text = true }):wait(1000)
  if ps_res.code ~= 0 then
    return 0
  end

  local ppid = {}
  local nvim_pids = {}
  for line in (ps_res.stdout or ''):gmatch '[^\r\n]+' do
    local pid_s, ppid_s, comm = line:match '^%s*(%d+)%s+(%d+)%s+(.+)$'
    if pid_s then
      local pid = tonumber(pid_s)
      ppid[pid] = tonumber(ppid_s)
      local base = comm:match '([^/]+)$' or comm
      if base == 'nvim' then
        table.insert(nvim_pids, pid)
      end
    end
  end

  local function pane_of(q)
    while q and ppid[q] and q > 1 do
      if pane_pids[q] then
        return q
      end
      q = ppid[q]
    end
    return nil
  end

  local own = pane_of(self_pid)
  local found = {}
  for _, p in ipairs(nvim_pids) do
    local f = pane_of(p)
    if f and f ~= own then
      found[f] = true
    end
  end
  return vim.tbl_count(found)
end

local _padding_inflight = false
local _exiting = false

-- `alacritty msg` fails transiently (EPIPE / ENOTCONN) ~1-2% of the time, so retry in Lua without /bin/sh.
local function _alacritty_msg_retry(args, attempt, on_done)
  if _exiting then
    if on_done then
      on_done()
    end
    return
  end
  vim.system(args, {}, function(res)
    if res.code == 0 or attempt >= 5 or _exiting then
      if on_done then
        on_done()
      end
      return
    end
    vim.defer_fn(function()
      _alacritty_msg_retry(args, attempt + 1, on_done)
    end, 50)
  end)
end

local function add_padding()
  _padding_inflight = true
  _get_vars_async(function(vars)
    if not vars[1] or vars[1] == '' or not vars[2] or vars[2] == '' then
      _padding_inflight = false
      return
    end
    _alacritty_msg_retry({
      _resolve_bin(),
      'msg',
      '--socket',
      vars[1],
      'config',
      '-w',
      vars[2],
      'window.padding.x=0',
      'window.padding.y=0',
      'window.dynamic_padding=false',
    }, 1, function()
      _padding_inflight = false
    end)
  end)
end

local _alacritty_au = vim.api.nvim_create_augroup('alacritty_padding_au', {
  clear = true,
})

vim.api.nvim_create_user_command('Padding', add_padding, {})
vim.api.nvim_create_autocmd('VimEnter', {
  group = _alacritty_au,
  callback = add_padding,
  once = true,
})

vim.api.nvim_create_autocmd('VimLeavePre', {
  group = _alacritty_au,
  callback = function()
    _exiting = true
    local function run()
      -- Must finish before nvim exits (and before the next nvim starts), otherwise a late reset
      -- can overwrite the next instance's padding removal.
      if _padding_inflight then
        vim.wait(300, function()
          return not _padding_inflight
        end, 10)
      end

      local vars = _get_vars_sync()
      if not vars[1] or vars[1] == '' or not vars[2] or vars[2] == '' then
        return
      end

      if _is_tmux and _other_tmux_nvim_panes(vim.uv.os_getpid()) > 0 then
        return
      end

      local bin = _resolve_bin()
      for _ = 1, 5 do
        local r = vim.system({ bin, 'msg', '--socket', vars[1], 'config', '-w', vars[2], '-r' }):wait(500)
        if r.code == 0 then
          break
        end
        vim.uv.sleep(50)
      end
    end
    pcall(run)
  end,
  once = true,
})
