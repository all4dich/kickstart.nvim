# Kickstart

If you are a VS Code user, I won’t say anything. However, if you are a Vim
user, you must use Neovim. The reason is that Neovim provides better plugins,
better UI, and most importantly LSP support. It’s not a stretch to say that
Neovim is the future.

That being said, Neovim has a steep learning curve even for Vim experts. This
is where Kickstart comes in. Kickstart will help you understand how to set
up Neovim, providing a starting point to foster your own setting. What's more,
on top of the original kickstart, I added my own setting.

![dashboard](./.img/dashboard.png)

![overview](./.img/overview.png)



## Features
* Session Management (via [persisted.nvim](https://github.com/olimorris/persisted.nvim))
  - Project-based session handling
  - No more hassle of manually opening files: Just open your project and your
    session is restored

* LSP support that provides:
  - Jump-to-definition, find-references and more powered by Snacks.picker.  
  - Static analysis
    ![diagnostic_hover](./.img/diagnostic_hover.png)
  - Auto completion
    ![autocompletion](./.img/autocompletion.png)
  - Formatting

* Better highlighting

  ![nvim-treesitter](./.img/treesitter.png)

  Treesitter-based highlighting (left) vs Traditional highlighting (right)

* Git Integration

  ![git_integration](./.img/git_integration.png)

* Highlight marker

  ![marker](./.img/marker.png)

* Yank (copy) to the system clipboard and vice versa

  ![yank](./.img/yank.gif)

* Markview that enriches markdown previews
  ![markview](./.img/markview.png)

* Which-key that helps you use key mappings
  ![which-key](./.img/which-key.png)



## Prerequisites

You should set up a good environment to make your neovim life easier. Neovim
is running in the following environments:

* Ubuntu 20.04 or above

* [Windows Terminal](https://docs.microsoft.com/en-us/windows/terminal/get-started)

* Set
  [CaskaydiaCoveNerdFont-Regular.ttf](https://github.com/ryanoasis/nerd-fonts/releases/download/v3.2.1/CascadiaCode.zip)
  by default to your terminal.



## Setting up the Environment

1. Install the following packages. It could be a overkill to install all
   packages. Some of them might not be necessary depending on your environment.
   However, note that if you encounter any unexpected symptom throughout this
   guide, come back here and see what is missing.

   ```bash
   sudo apt install ssh keychain make cmake python3-cryptography \
   clang-format automake autoconf pkg-config python3-pip clang \
   libtool-bin npm curl build-essential unzip gettext ninja-build \
   clang-tidy yacc libevent-dev bison libncurses-dev libsqlite3-dev
   ```

   ```bash
   ## Install Homebrew package manager
   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

   ## Install required packages
   brew install autoconf automake libtool pkg-config pcre2 wget ninja gettext cmake unzip curl
   
   ```

2. Install [universal-ctags](https://github.com/universal-ctags/ctags)

   ```bash
   sudo apt-get install libjansson-dev
   mkdir ~/.local/src; cd ~/.local/src
   git clone https://github.com/universal-ctags/ctags.git --depth=1
   cd ctags
   ./autogen.sh
   ./configure --prefix=$HOME/.local/
   make
   make install
   ```

3. Install tmux

   I strongly recommend using tmux if you haven't already. If you have a root
   privilege, `sudo apt install tmux` will do. If the version is lower 
   than 3.2a in your Ubuntu or if you don't have a root privilege, you may 
   as well build tmux >= 3.2a to enjoy true color. libevent and ncurses are
   prerequisites. See [this page](https://github.com/tmux/tmux/wiki/Installing). 
   I describe the tmux build command as an example as follows:

   ```bash
   cd ~/.local/src
   git clone https://github.com/tmux/tmux.git
   cd tmux
   ./autogen.sh
   ./configure --prefix=${HOME}/.local \ 
   CFLAGS="-I${HOME}/.local/include \
   -I${HOME}/.local/include/ncurses" \
   LDFLAGS="-L${HOME}/.local/include \
   -L${HOME}/.local/include/ncurses -L${HOME}/.local/lib"
   make && make install
   ```

   ```bash
   # 1. For Mac - Use brew
   brew install tmux

   # 2. Change `configure`'s argument 
   ./configure --prefix=${HOME}/.local --enable-utf8proc
   ```

   Install tpm (Tmux Plugin Manager)

   ```bash
   cd
   wget https://raw.githubusercontent.com/all4dich/dotfiles/refs/heads/main/.tmux.conf
   wget https://raw.githubusercontent.com/all4dich/dotfiles/refs/heads/main/truecolor-test
   cd ~/.local/src
   git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
   tmux
   ```

   Press `<leader>`, i.e., `Ctrl+a` in this setting and then press `I`
   (capital) to install tmux plugins. You may want to run 
   [`truecolor-test`](https://github.com/all4dich/dotfiles/blob/main/truecolor-test)
   to check if true color is working correctly.

4. Install misc packages for Neovim

   ```bash
   sudo apt install ripgrep fzf fd-find bear
   ln -s $(which fdfind) ~/.local/bin/fd
   ```
> [!Note]
> `fd` or `fdfind` in Ubuntu is too old. You'd better copy the prebuilt fd
> from [here](https://github.com/sharkdp/fd/releases) to ${HOME}/.local/bin

5. Install the tree-sitter CLI (0.26.1 or later), which nvim-treesitter uses
   to build parsers. Don't install it via npm.

   ```bash
   brew install tree-sitter-cli
   ```

> [!Note]
> Ubuntu's `tree-sitter-cli` package may be older than 0.26.1. If so, copy the
> prebuilt binary from [here](https://github.com/tree-sitter/tree-sitter/releases)
> to ${HOME}/.local/bin.



## Installing Neovim

```bash
sudo apt install ninja-build gettext cmake unzip curl build-essential
cd ~/.local/src
git clone https://github.com/neovim/neovim
cd neovim
git checkout tags/v0.12.6
make distclean <- if necessary
make deps <- if necessary
make CMAKE_EXTRA_FLAGS="-DCMAKE_INSTALL_PREFIX=${HOME}/.local" CMAKE_BUILD_TYPE=Release
rm -rf $VIMRUNTIME <- Mostly ~/.local/share/nvim/runtime
make install
pip3 install pynvim
```



## Installing Kickstart

```bash
cd ~/.local/src
git clone https://github.com/all4dich/kickstart.nvim.git
cd
mkdir .config
ln -s ~/.local/src/kickstart.nvim ~/.config/nvim
nvim
```



## Setting up LSP

To enable LSP, you must install a language server that fits your language.
Run `:Mason` in the nvim commandline. Just then, you will see the following
screen.

![mason](./.img/mason.png)

You can select a LSP that you want to install by pressing `i`. If you encounter
an error, read the error message. You might need to install some dependent
packages such as *python3.10-venv*, etc. 

After installing the LSP, you need to specify the LSP name in the `mason`
table of `servers` in init.lua as follows:

```lua
local servers = {
  mason = {
    clangd = {},
    pylsp = {},
    lua_ls = {},
    -- To override a server's defaults, set fields such as `cmd` or `settings`:
    -- clangd = { cmd = { 'clangd', '--background-index' } },
  },
  -- Servers installed outside Mason go here.
  others = {},
}
```

clang-tidy diagnostics come from nvim-lint, not from a clangd flag.
> [!Note]
> As for C or C++, you need to create 
> `compile_commands.json`. `compile_commands.json` can be created by *bear*.
> You can [see how to use
> bear](https://github.com/rizsotto/Bear?tab=readme-ov-file#how-to-use).
> When you succeed in creating the json file, you are ready to move on.



## Basic Usage

* `F1`: Which key that shows key mappings

* `F2`: Save the current file

* `F3`: Toggle tagbar, source code browser on the right side

* `Esc`: Clear all marks

* `alt+,`, `alt+.`: Go to the tab on the left/right

* `alt+h`, `alt+l`, `alt+k`, `alt+j`:  Move between nvim panes

* `alt+c`: Close the current buffer (asks whether to save if it has unsaved changes).

* `<leader>w`: Mark the keyword under the cursor with vim-mark. See more mappings [here](https://github.com/inkarkat/vim-mark?tab=readme-ov-file#usage)

* `<leader>m`, `<leader>M`: Search / stop searching the word under the cursor with
  [interestingwords.nvim](https://github.com/Mr-LLLLL/interestingwords.nvim).
  `<leader>k`, `<leader>K`: Color / uncolor it.
* `K`: Shows a function prototype in a pop up.

  ![hover](./.img/hover.png)

* `[d` and `]d`: Prev/Next diagnostic message.



## Tmux Usage

You can find the intuitive mappings [here](https://github.com/tmux-plugins/tmux-pain-control).



## Persisted Usage for Session Management

Add the root of your source directory to `allowed_dirs`:
```lua
 'olimorris/persisted.nvim',
 ...
 config = function()
   local utils = require 'persisted.utils'
   local allowed_dirs = {
     '~/.local/src',
   }
 ...
 end
```



## Gitsigns Usage

This plugin is convenient to stage, reset and navigate hunks. Check out the [keymaps](https://github.com/lewis6991/gitsigns.nvim?tab=readme-ov-file#keymaps)



## Diffview Usage

Diffview allows you to cycle through diffs for all modified files for any git
rev, not to mention super convenient to resolve all conflicts. You can start
Diffview by pressing the following commands. Once you get in, you can press `g?` to see all 
mappings.

* `<leader>do`: Open diffview that shows differences against the current index

* `<leader>df`: Open a file history that allows you to list all the commits.

* `<leader>dF`: Open all files history view that allows you to list all the commits.

* `<leader>dc`: Close diffview



## Git Usage

These keys follow the Spacemacs `SPC g` layout where it has an equivalent.

| Key | Action |
|-----|--------|
| `<leader>gs` | Git status ([Neogit](https://github.com/NeogitOrg/neogit)); press `?` inside for its menus |
| `<leader>g0l` | Repo log, searchable; `<Enter>` shows the commit in Diffview |
| `<leader>g0L` | Log of the current branch (Neogit); for all branches, `<leader>gs` then `l` `b` |
| `<leader>gb` | Blame the whole file |
| `<leader>gS` / `<leader>gU` | Stage / unstage the current file |
| `<leader>gfd` | Diff the current file against the index |
| `<leader>gfl` | File log; `<Enter>` shows the commit in Diffview |
| `<leader>gt` | File history in Diffview |
| `<leader>gr` | Resolve merge conflicts in Diffview |
| `<leader>gB` | Branches; `<Enter>` checks out |
| `<leader>gz` | Stashes; `<Enter>` applies |
| `<leader>gF` / `<leader>gP` | Pull / push menu (Neogit) |
| `<leader>gp` / `<leader>gi` | GitHub pull requests / issues (needs the [`gh`](https://cli.github.com/) CLI, signed in) |
| `<leader>gll` / `<leader>glL` | Open / copy a link to the current line or selection |
| `<leader>glp` / `<leader>glP` | Open / copy a permalink |
| `<leader>gm` / `<leader>gM` | AI commit message: review first / commit immediately |
| `<leader>gc` / `<leader>gC` | The same with Claude Code on your Claude subscription, instead of Copilot |

In the Neogit log, these keys open a menu that acts on the commit under the cursor:
`r` rebase, `m` merge, `A` cherry-pick, `v` revert, `X` reset, `b` branch, `t` tag.
The log refreshes itself after changes made in Neogit; `<C-r>` refreshes it by hand.
In the Neogit status, `c` then `m` writes an AI message for the staged changes and lets you
review it; `c` then `M` commits with it immediately. `g` and `G` do the same with Claude.
In an open commit message buffer, `<leader>gm` (normal mode) replaces the message with an AI one
instead of starting a new commit; `u` undoes it. `<leader>gc` does the same with Claude.
For a squash (rebase or `merge --squash`) it replaces all the original messages with one that
describes the combined change. For an amend or reword with nothing staged, it describes the whole commit.
AI messages are written in the background, so you can keep working while the AI answers. If you
edited the commit message in the meantime, yours stays and the AI one goes to register `m` (`"mp`
pastes it). If the staged changes are different by then, nothing is committed without your review.
Lock files are sent to the AI by name only.
Claude messages need the `claude` CLI, logged in with `claude auth login`. API keys in the
environment are ignored, and nothing is sent if the subscription login isn't the one in use.
In the interactive rebase editor, `<C-c><C-c>` applies the plan and `<C-c><C-k>` aborts it.

Blame and the single-file commands use [fugitive](https://github.com/tpope/vim-fugitive).



## Comment Usage
This helps you write comments. See all mappings [here](https://github.com/numToStr/Comment.nvim?tab=readme-ov-file#-usage).




## Snacks.picker Usage

![telescope](./.img/telescope.png)

Snacks.picker and Telescope help you navigate the code. To perform picker
searching, refer to the following keymaps:

| keymap | desc |
|--------|------|
| `<leader>fb` | Open file browser |
| `<leader>sf` | Lists files in your current working directory, respects .gitignore |
| `<leader>sg` | Search for a string in your current working directory and get results live as you type |
| `<leader>sh` | Search Help |
| `<leader>sm` | Search Man pages |
| `<leader>sp` | Search Project |
| `<leader>ss` | Search Select Picker |
| `<leader>sw` | Searches for the string under your cursor or selection in your current working directory |
| `gra` | Execute a code action |
| `grc` | Lists LSP incoming calls for word under the cursor |
| `grd` | Goto the definition of the word under the cursor |
| `grD` | Goto the declaration, e.g., in C this would take you to the header |
| `gri` | Jump to the implementation of the word under your cursor |
| `grn` | Rename the variable under your cursor
| `gO` | Find all the symbols in your current document |
| `grr` | Find references for the word under your cursor |
| `grt` | Jump to the type of the word under your cursor |

FYI, `grn`, `gra`, `grr`, `gri` and `gO` are Neovim default mappings since
v0.11.0, and `grt` since v0.12.0. This config points most of them at
Snacks.picker. `grd`, `grD` and `grc` are added by this config.

For the file browser mappings, see [here](https://github.com/nvim-telescope/telescope-file-browser.nvim?tab=readme-ov-file#mappings). 
Note that `goto_parent_dir` is mapped to `u` due to the conflict between
Telescope and file browser. The bug report has been submitted.

For the other picker mappings, see [here](https://github.com/folke/snacks.nvim/blob/main/docs/picker.md#general).
