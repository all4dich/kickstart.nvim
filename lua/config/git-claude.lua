-- ~/.config/nvim/lua/config/git-claude.lua
--
-- AI commit messages from Claude Code, using only your Claude subscription (claude.ai
-- login). API keys are never used, not even as a fallback: see the three steps below.
-- Works like the Copilot commands in git-commit.lua, which does the git side.

local git_commit = require("config.git-commit")

-- 1. `claude -p` runs on the subscription login, but these variables replace that login
-- without asking, so Claude doesn't get them.
local API_CREDENTIALS = {
  "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN",
  "ANTHROPIC_PROFILE", "ANTHROPIC_IDENTITY_TOKEN", "ANTHROPIC_IDENTITY_TOKEN_FILE", "ANTHROPIC_FEDERATION_RULE_ID",
}

local function subscription_env()
  local env = vim.fn.environ()
  for _, name in ipairs(API_CREDENTIALS) do
    env[name] = nil
  end
  return env
end

-- 2. Before each request, `claude auth status` must show a subscription login.
-- Returns what is wrong, or nil if it does.
local function login_problem(result)
  local ok, status = pcall(vim.json.decode, result.stdout or "")
  if not ok or type(status) ~= "table" then
    return "`claude auth status` failed. Try `claude update`.\n" .. vim.trim(result.stderr or "")
  end
  if not status.loggedIn then
    return "Not logged in. Run `claude auth login` in a terminal and choose your Claude subscription."
  end
  -- oauth_token is a subscription token if it comes from `claude setup-token`, which goes in
  -- CLAUDE_CODE_OAUTH_TOKEN. Other tokens are reported the same way, so don't trust those.
  local setup_token = status.authMethod == "oauth_token" and vim.env.CLAUDE_CODE_OAUTH_TOKEN
  if status.apiKeySource then
    return ("Claude Code has an API key from `%s`, so nothing was sent. Remove it from your Claude settings, "):format(status.apiKeySource)
      .. "or run `claude auth logout` and then `claude auth login` with your Claude subscription."
  end
  if status.authMethod ~= "claude.ai" and not setup_token then
    return ("Claude Code uses `%s` instead of your Claude subscription, so nothing was sent. "):format(status.authMethod or "?")
      .. "Run `claude auth login` and choose your subscription."
  end
end

local claude = {
  name = "Claude",
  command = function(on_ready)
    local env = subscription_env()
    local started, err = pcall(vim.system, { "claude", "auth", "status" }, { text = true, timeout = 15000, env = env, clear_env = true },
      vim.schedule_wrap(function(result)
        local problem = login_problem(result)
        if problem then
          vim.notify(problem, vim.log.levels.ERROR)
          return
        end
        -- 3. `--setting-sources ""` skips settings files. A repo's .claude/settings.json can
        -- hold an API key that `claude -p` uses and `claude auth status` doesn't show.
        --
        -- Claude only has to turn text into text: no tools, and none of the hooks, MCP
        -- servers, plugins or CLAUDE.md that slow it down. Don't use `--bare` for that,
        -- because it ignores the subscription login.
        on_ready({
          "claude", "-p", "--setting-sources", "", "--safe-mode", "--tools", "", "--no-session-persistence", "--effort", "low",
          "--system-prompt", "You write git commit messages. Reply with the commit message only.",
        }, env)
      end))
    if not started then
      vim.notify("Could not run claude:\n" .. err, vim.log.levels.ERROR)
    end
  end,
}

-- :ClaudeCommit  → generate message, open fugitive's commit buffer pre-filled
vim.api.nvim_create_user_command("ClaudeCommit", function()
  git_commit.commit(true, claude)
end, { desc = "Generate commit message with Claude and open commit buffer" })

-- :ClaudeCommitNow → same, but commit immediately without the edit buffer
vim.api.nvim_create_user_command("ClaudeCommitNow", function()
  git_commit.commit(false, claude)
end, { desc = "Generate commit message with Claude and commit immediately" })

-- <leader>gc in a commit buffer → generate the message in place
vim.api.nvim_create_autocmd("FileType", {
  pattern = "gitcommit",
  group = vim.api.nvim_create_augroup("GitCommitMessageClaude", {}),
  callback = function(args)
    vim.keymap.set("n", "<leader>gc", function()
      git_commit.insert_commit_message(args.buf, claude)
    end, { buffer = args.buf, desc = "Claude: generate commit message" })
  end,
})

-- Keymaps. <leader>gm/gM stay with Copilot.
vim.keymap.set("n", "<leader>gc", "<cmd>ClaudeCommit<cr>",    { desc = "Claude: commit (review)" })
vim.keymap.set("n", "<leader>gC", "<cmd>ClaudeCommitNow<cr>", { desc = "Claude: commit (auto)" })
