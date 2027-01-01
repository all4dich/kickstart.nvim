-- ~/.config/nvim/lua/config/git-commit.lua
--
-- Generates commit messages using GitHub Copilot's CLI (`copilot -p`).

-- Message rules for squashed and rewritten commits, the same as in ~/.spacemacs
-- (`my/copilot-chat-commit-prompt').
local REWRITE_RULES = [[
You write git commit messages that follow the Conventional Commits 1.0.0
specification (https://www.conventionalcommits.org/en/v1.0.0/).

/// OUTPUT CONTRACT (CRITICAL) ///
- Output ONLY the raw commit message text.
- DO NOT output conversational text (e.g. 'Here is the message').
- DO NOT use markdown code blocks (```).

/// STRUCTURE ///
<type>[optional scope]: <description>

[optional body]

[optional footer(s)]

/// HEADER ///
- type is REQUIRED, lowercase, one of:
  feat     - adds a new feature (MUST be used for new features)
  fix      - fixes a bug (MUST be used for bug fixes)
  docs     - documentation only
  style    - formatting only, no change in meaning
  refactor - code change that neither fixes a bug nor adds a feature
  perf     - performance improvement
  test     - adding or correcting tests
  build    - build system or external dependencies
  ci       - CI configuration and scripts
  chore    - other maintenance (configuration, tooling, housekeeping)
  revert   - reverts a previous commit
- If the change mixes kinds, use the type of the most significant one.
- scope is OPTIONAL: one lowercase noun naming the affected area of the
  codebase, in parentheses directly after the type, e.g. fix(parser):.
  Omit it when no single area fits.
- After type/scope (and optional !) comes a colon and ONE space, then
  the description.
- description: imperative mood ('add', not 'added' or 'adds'), starts
  lowercase, no trailing period.
- Keep the whole header within 72 characters (aim for 50).

/// BODY (optional; omit for trivial changes) ///
- Exactly one blank line after the header.
- Use '- ' bullet points, one per notable change.
- Explain what changed and why, not how.
- Wrap lines at 72 characters.

/// BREAKING CHANGES ///
- Only when the diff breaks backward compatibility (removed or renamed
  public API, changed configuration keys, defaults or key bindings that
  users rely on): put '!' immediately before the colon, e.g.
  feat(api)!: ..., AND add the footer
  'BREAKING CHANGE: <what breaks and how to migrate>'.
- Never invent breaking changes.

/// FOOTERS (optional) ///
- One blank line after the body, one per line, as 'Token: value'.
- Tokens use '-' instead of spaces (e.g. 'Refs: #123'); only
  'BREAKING CHANGE' contains a space and it MUST be uppercase.
- Never invent issue numbers, or reviewers

/// EXAMPLES ///
docs: correct spelling of CHANGELOG

feat(lang): add Polish language

fix: prevent racing of requests

- Introduce a request id and a reference to the latest request
- Dismiss incoming responses other than from the latest request

feat(api)!: send an email to the customer when a product is shipped

BREAKING CHANGE: orders now require a customer email address

]]

-- Lock files are long, generated and say little about a change, so the AI gets their
-- names instead of their contents.
local LOCK_FILES = { "*.lock", "package-lock.json", "npm-shrinkwrap.json", "pnpm-lock.yaml", "go.sum", "lazy-lock.json" }
local WITHOUT_LOCK_FILES = { "--", ":/" }
for _, name in ipairs(LOCK_FILES) do
  table.insert(WITHOUT_LOCK_FILES, ":(top,exclude,glob)**/" .. name)
end

-- Run git in `repo` = { args = global git options, env = extra environment }.
-- Returns its output and whether it succeeded.
local function run_git(repo, ...)
  local cmd = vim.iter({ "git", repo.args or {}, ... }):flatten():totable()
  local result = vim.system(cmd, { env = repo.env, text = true }):wait()
  return result.stdout or "", result.code == 0
end

-- Identifies exactly what is staged, to notice changes made while the AI is writing.
local function staged_state(repo, base)
  return run_git(repo, "diff", "--cached", "--raw", "--no-abbrev", base or {})
end

-- A provider writes the messages: { name, command(on_ready) }. command() calls
-- on_ready(cmd, env) with the command to run, which gets the prompt on stdin, and its
-- complete environment (nil: Neovim's own). It notifies the user itself if it can't.
-- lua/config/git-claude.lua adds a second provider.
local copilot = {
  name = "Copilot",
  -- Copilot only has to turn text into text, so leave out everything that makes it an
  -- agent: that is most of the request, and low effort cuts the thinking before the reply.
  -- `--silent` strips the stats footer so stdout is just the model's reply.
  -- `--no-color` avoids ANSI escapes leaking into the commit message.
  command = function(on_ready)
    on_ready({
      "copilot", "--model", "claude-opus-5.5", "--reasoning-effort", "low",
      "--available-tools=none", "--disable-builtin-mcps", "--no-custom-instructions",
      "--silent", "--no-color",
    })
  end,
}

local running_job -- the running request, if any

-- Ask the provider for a message in the background, then call on_done(message, check_staged).
-- check_staged() says what became of the staged changes that the message describes:
-- "same", "changed" or "gone" (nothing is staged any more).
-- Nothing is called when generation fails; the user gets a notification instead.
--
-- opts.provider: who writes the message
-- opts.repo:     repository to use, see run_git
-- opts.base:     commit to diff the index against (default: HEAD)
-- opts.prompt:   text to put before the diff, in place of the default rules
local function generate_commit_message(opts, on_done)
  if running_job then
    vim.notify("AI is already writing a commit message.", vim.log.levels.WARN)
    return
  end

  local provider, repo, base = opts.provider, opts.repo, opts.base or {}
  local state, ok = staged_state(repo, base)
  if not ok then
    vim.notify("Not a git repo?", vim.log.levels.ERROR)
    return
  end
  if state == "" then
    vim.notify("Nothing staged. Run `:Git add -A` or stage hunks first.", vim.log.levels.WARN)
    return
  end

  local prompt = opts.prompt or [[
Write a conventional-commit message for the following staged diff.

Rules:
- First line: <type>(<scope>): <summary>  (max 72 chars, imperative mood, no trailing period)
- Types: feat, fix, docs, style, refactor, perf, test, build, ci, chore, revert
- If the change is non-trivial, add a blank line then a body (wrap at 72 cols) explaining WHY.
- Output ONLY the commit message. No preamble, no code fences, no explanation.

Diff:
]]

  local diff = run_git(repo, "diff", "--cached", base, WITHOUT_LOCK_FILES)
  local all_files = run_git(repo, "diff", "--cached", "--name-only", base)
  local sent_files = run_git(repo, "diff", "--cached", "--name-only", base, WITHOUT_LOCK_FILES)
  if sent_files == "" then
    diff = "Only lock files changed:\n" .. run_git(repo, "diff", "--cached", "--stat", base)
  elseif sent_files ~= all_files then
    local sent = vim.split(sent_files, "\n")
    local skipped = vim.tbl_filter(function(file) return not vim.list_contains(sent, file) end, vim.split(all_files, "\n"))
    diff = diff .. "\nLock files also changed (contents not shown): " .. table.concat(skipped, ", ") .. "\n"
  end

  provider.command(function(cmd, env)
    if running_job then return end
    -- The prompt goes through stdin because a big diff doesn't fit in an argument.
    local system_opts = { stdin = prompt .. diff, text = true, timeout = 180000, env = env, clear_env = env ~= nil }
    local started, job = pcall(vim.system, cmd, system_opts, vim.schedule_wrap(function(result)
      running_job = nil
      local msg = vim.trim(result.stdout or "")
      if result.code ~= 0 or msg == "" then
        local reason = result.code == 124 and "no answer after 3 minutes" or vim.trim((result.stderr or "") .. "\n" .. msg)
        vim.notify(provider.name .. " failed:\n" .. reason, vim.log.levels.ERROR)
        return
      end
      msg = msg:gsub("^```%w*\n", ""):gsub("\n```$", "")
      on_done(msg, function()
        local now = staged_state(repo, base)
        return now == state and "same" or now == "" and "gone" or "changed"
      end)
    end))
    if not started then
      vim.notify("Could not run " .. cmd[1] .. ":\n" .. job, vim.log.levels.ERROR)
      return
    end
    running_job = job
    vim.notify(provider.name .. " is writing the commit message. You can keep working.", vim.log.levels.INFO)
  end)
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("GitCommitJob", {}),
  callback = function()
    if running_job then running_job:kill("sigterm") end
  end,
})

-- Keep a message that can't be used directly where the user can paste it from.
local function save_message(msg, why)
  vim.fn.setreg("m", msg, "l")
  vim.notify(why .. ' The AI message is in register m: paste it with "mp', vim.log.levels.WARN)
end

-- Opening a window from a picker or a Neogit menu closes that window, which can take the
-- commit buffer with it, and git would then commit without the user's review.
local function in_temporary_window()
  return vim.api.nvim_win_get_config(0).relative ~= "" or vim.bo.filetype == "NeogitPopup" or vim.fn.getcmdwintype() ~= ""
end

-- Call fn in normal mode, so that a window doesn't open under the user's typing.
local function when_in_normal_mode(fn, notified)
  if vim.api.nvim_get_mode().mode == "n" and not in_temporary_window() then
    fn()
    return
  end
  if not notified then
    vim.notify("Commit message ready. Continuing when you are back in a normal window and mode.", vim.log.levels.INFO)
  end
  vim.defer_fn(function() when_in_normal_mode(fn, true) end, 200)
end

local function is_editing_commit(git_dir)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
    if vim.fs.basename(name) == "COMMIT_EDITMSG" and vim.uv.fs_realpath(vim.fs.dirname(name)) == vim.uv.fs_realpath(git_dir) then
      return true
    end
  end
  return false
end

-- Generate a message and commit with it through fugitive.
-- review: open the commit buffer instead of committing straight away.
-- provider: who writes the message (default: Copilot).
local function commit(review, provider)
  -- Remember the repository: another buffer may be current when the message arrives.
  local git_dir = vim.fn.FugitiveGitDir()
  if git_dir == "" then
    git_dir = vim.trim((run_git({}, "rev-parse", "--absolute-git-dir")))
  end
  if git_dir == "" then
    vim.notify("Not a git repo?", vim.log.levels.ERROR)
    return
  end

  generate_commit_message({ provider = provider or copilot, repo = { args = { "--git-dir=" .. git_dir } } }, function(msg, check_staged)
    when_in_normal_mode(function()
      if is_editing_commit(git_dir) then
        save_message(msg, "A commit is already being edited.")
        return
      end
      local staged = check_staged()
      if staged == "gone" then
        vim.notify("Nothing is staged any more, so the AI message was dropped.", vim.log.levels.WARN)
        return
      end

      local tmp = vim.fn.tempname()
      vim.fn.writefile(vim.split(msg, "\n"), tmp)
      -- Same as `:Git commit`, but for git_dir instead of the current buffer's repository.
      local function git_commit(mods, args)
        vim.cmd(vim.fn["fugitive#Command"](-1, -1, 0, 0, mods, "commit " .. args .. " -F " .. vim.fn.shellescape(tmp), git_dir))
      end

      if review or staged == "changed" then
        -- Force a bottom horizontal split for the commit buffer.
        git_commit("botright", "-e")
        vim.defer_fn(function() os.remove(tmp) end, 5000)
        if staged == "changed" then
          vim.notify("The staged changes are different from the ones the AI saw. Check the message before committing.", vim.log.levels.WARN)
        end
      else
        git_commit("", "")
        os.remove(tmp)
      end
    end)
  end)
end

-- :GitCommit  → generate message, open fugitive's commit buffer pre-filled
vim.api.nvim_create_user_command("GitCommit", function()
  commit(true)
end, { desc = "Generate commit message with Copilot and open commit buffer" })

-- :GitCommitNow → same, but commit immediately without the edit buffer
vim.api.nvim_create_user_command("GitCommitNow", function()
  commit(false)
end, { desc = "Generate commit message with Copilot and commit immediately" })

-- Generate a message into an open commit buffer, replacing the current message but
-- keeping git's comment lines. Works for Neogit, fugitive and `git commit`.
local function insert_commit_message(buf, provider)
  local squash -- "rebase" or "merge" when several commits are being squashed into one
  -- The buffer's file is in the git dir of the repository being committed to, which
  -- isn't always the one in Neovim's working directory.
  local repo = {}
  local git_dir = vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
  if vim.fn.filereadable(git_dir .. "/HEAD") == 1 then
    repo.args = { "--git-dir=" .. git_dir }
    -- `git commit --all` and `git commit <file>` keep what they will commit in a
    -- temporary index while the message is being edited.
    local index = vim.fn.glob(git_dir .. "/next-index-*.lock", true, true)[1] or (git_dir .. "/index.lock")
    if not vim.env.GIT_INDEX_FILE and vim.fn.filereadable(index) == 1 then
      repo.env = { GIT_INDEX_FILE = index }
    end
    if vim.fn.filereadable(git_dir .. "/rebase-merge/message-squash") == 1 then
      squash = "rebase"
    elseif vim.fn.filereadable(git_dir .. "/SQUASH_MSG") == 1 and vim.fn.isdirectory(git_dir .. "/rebase-merge") == 0 then
      squash = "merge"
    end
  end

  local comment_char = vim.trim((run_git(repo, "config", "--get", "core.commentChar")))
  if #comment_char ~= 1 then comment_char = "#" end

  local function is_comment(line) return vim.startswith(line, comment_char) end

  -- The message ends where git's closing comments start. Comments can also come before
  -- that: a squash puts one above each original message. With `--verbose`, the diff
  -- follows a scissors line, so look no further than that.
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local message_end = #lines
  for i, line in ipairs(lines) do
    if is_comment(line) and line:find("^. %-+ >8 %-+$") then
      message_end = i - 1
      break
    end
  end
  while message_end > 0 and (is_comment(lines[message_end]) or not lines[message_end]:find("%S")) do
    message_end = message_end - 1
  end
  local comments_start = message_end + 1
  while lines[comments_start] and not is_comment(lines[comments_start]) do
    comments_start = comments_start + 1
  end

  local old_lines = vim.tbl_filter(function(line) return not is_comment(line) end, vim.list_slice(lines, 1, message_end))
  local old_message = vim.trim(table.concat(old_lines, "\n"))

  -- An autosquash commit is matched by its first line, so that line has to stay.
  local autosquash_line = not squash and (old_message:match("^fixup! [^\n]*") or old_message:match("^squash! [^\n]*"))

  -- What the new message has to describe. In a rebase, HEAD already holds the earlier
  -- commits of the squash, and in an amend or reword nothing is staged, so in both
  -- cases compare with the commit before HEAD.
  local base
  local rewrite = squash == "rebase"
  if not squash and old_message ~= "" then
    rewrite = staged_state(repo) == ""
  end
  if rewrite then
    base = vim.trim((run_git(repo, "rev-parse", "--verify", "-q", "HEAD^")))
    if base == "" then
      base = vim.trim((run_git(repo, "hash-object", "-t", "tree", "/dev/null"))) -- first commit
    end
  end

  local prompt
  if squash then
    prompt = REWRITE_RULES
      .. "These commits are being squashed into ONE commit. Write a single Conventional Commits "
      .. "message that describes the combined change as a whole, with the one type that best fits "
      .. "it. Use the original messages below only as context; do not list them one by one or "
      .. "mention that commits were squashed.\n\n"
  elseif rewrite then
    prompt = REWRITE_RULES
      .. "This commit's message is being rewritten. Write an improved message for the whole "
      .. "change. Use the original message below only as context.\n\n"
  end
  if prompt then
    prompt = prompt
      .. "<original_commit_messages>\n"
      .. vim.fn.strcharpart(old_message, 0, 8000)
      .. "\n</original_commit_messages>\n\nDiff to analyze:\n"
  end

  generate_commit_message({ provider = provider or copilot, repo = repo, base = base, prompt = prompt }, function(msg, check_staged)
    if not vim.api.nvim_buf_is_loaded(buf) then
      vim.notify("The commit buffer was closed, so the AI message was dropped.", vim.log.levels.INFO)
      return
    end
    if autosquash_line then msg = autosquash_line .. "\n\n" .. msg end
    -- Never overwrite what the user typed while waiting.
    if not vim.deep_equal(lines, vim.api.nvim_buf_get_lines(buf, 0, -1, false)) then
      save_message(msg, "You edited the commit message, so it was left alone.")
      return
    end
    if check_staged() ~= "same" then
      save_message(msg, "The changes being committed are different from the ones the AI saw.")
      return
    end

    local new_lines = vim.split(msg, "\n")
    table.insert(new_lines, "")
    vim.api.nvim_buf_set_lines(buf, 0, comments_start - 1, false, new_lines)
    if vim.api.nvim_get_current_buf() == buf then
      vim.api.nvim_win_set_cursor(0, { 1, 0 })
    end
    vim.notify("Commit message ready.", vim.log.levels.INFO)
  end)
end

-- <leader>gm in a commit buffer → generate the message in place. Normal mode only:
-- an insert-mode mapping starting with <Space> would delay typing spaces.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "gitcommit",
  group = vim.api.nvim_create_augroup("GitCommitMessage", {}),
  callback = function(args)
    vim.keymap.set("n", "<leader>gm", function()
      insert_commit_message(args.buf)
    end, { buffer = args.buf, desc = "Copilot: generate commit message" })
  end,
})

-- Keymaps
vim.keymap.set("n", "<leader>gm", "<cmd>GitCommit<cr>",    { desc = "Copilot: commit (review)" })
vim.keymap.set("n", "<leader>gM", "<cmd>GitCommitNow<cr>", { desc = "Copilot: commit (auto)" })

return { commit = commit, insert_commit_message = insert_commit_message }
