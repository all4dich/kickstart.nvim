-- ~/.config/nvim/lua/config/neogit-log.lua
--
-- Neogit's log view keeps showing the commits it was opened with. This adds
-- - <C-r> in the log view to list them again, as in Neogit's status
-- - the same refresh after a reset, rebase, commit or other change made in Neogit

local a = require('neogit.lib.async')
local git = require('neogit.lib.git')
local ui = require('neogit.buffers.log_view.ui')
local LogView = require('neogit.buffers.log_view')

local function count_commits(commits)
  return #vim.tbl_filter(function(commit) return commit.oid end, commits)
end

-- The open log view, also if it's in another tab.
local function open_log()
  local log = LogView.instance
  local win = log and log.buffer and log.buffer.win_handle
  if win and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == log.buffer.handle then return log, win end
end

-- List the log again with the same options, and as many commits as are shown now.
local function list_commits(log)
  local shown = log:commit_count()
  local commits = log.fetch_func(0) -- the first page
  local page = count_commits(commits)
  if shown > page then commits = log.fetch_func(shown - page) end -- `+` had loaded more
  return commits
end

-- The log of the current branch follows HEAD, so its title has to change on a checkout.
local function update_title(log, branch)
  local win = log.buffer.header_win_handle
  if branch and log.current_branch and branch ~= log.current_branch and win and vim.api.nvim_win_is_valid(win) then
    log.header = 'Commits in ' .. branch
    log.current_branch = branch
    vim.api.nvim_buf_set_lines(vim.api.nvim_win_get_buf(win), 0, -1, false, { ' ' .. log.header })
  end
end

local function commit_at(log, line)
  local component = log.buffer.ui:_find_component_by_index(line, function(node) return node.options.oid ~= nil end)
  return component and component.options.oid
end

local refresh = a.void(function(log)
  local permit = log.refresh_lock:acquire()
  local ok, commits = pcall(list_commits, log)
  local branch = vim.trim(vim.fn.system({ 'git', '-C', log.worktree, 'symbolic-ref', '--short', '-q', 'HEAD' }))
  a.util.scheduler()

  local current_log, win = open_log()
  if ok and current_log == log then
    -- Keep the cursor on its commit. If that is gone, rendering keeps it on its line.
    local cursor = vim.api.nvim_win_get_cursor(win)
    local oid = commit_at(log, cursor[1])
    log.commits = commits
    log.buffer.ui:render(unpack(ui.View(commits, log.remotes, log.internal_args)))
    for line = 1, oid and vim.api.nvim_buf_line_count(log.buffer.handle) or 0 do
      if commit_at(log, line) == oid then
        vim.api.nvim_win_set_cursor(win, { line, cursor[2] })
        break
      end
    end
    update_title(log, branch ~= '' and branch or nil)
  end
  permit:forget()
end)

local group = vim.api.nvim_create_augroup('NeogitLogRefresh', {})

vim.api.nvim_create_autocmd('FileType', {
  pattern = 'NeogitLogView',
  group = group,
  callback = function(args)
    local log = LogView.instance
    log.worktree = git.repo.worktree_root
    local branch = git.branch.current()
    if branch and log.header == 'Commits in ' .. branch then log.current_branch = branch end
    vim.keymap.set('n', '<C-r>', function() refresh(log) end, { buffer = args.buf, desc = 'Refresh log' })
  end,
})

-- Neogit announces every change it makes, and fugitive the AI commits.
local NOT_A_CHANGE = { NeogitStatusRefreshed = true, NeogitRefsRefreshed = true, NeogitDiffLoaded = true, NeogitEditorClosed = true }
local pending = false

vim.api.nvim_create_autocmd('User', {
  pattern = { 'Neogit*', 'FugitiveChanged' },
  group = group,
  callback = function(args)
    if pending or NOT_A_CHANGE[args.match] or not open_log() then return end
    pending = true -- one action can announce several changes
    vim.defer_fn(function()
      pending = false
      local log = open_log()
      if log and log.worktree == git.repo.worktree_root then refresh(log) end
    end, 100)
  end,
})
