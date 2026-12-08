
-- This file contains plugin setup and vim configuration that rarely changes
-- Lazy.nvim doesn't support re-eval, so this is only loaded once on startup

local M = {}

-- LAZY.NVIM BOOTSTRAP -------------------------------------------------------------------------------------------

local lazy_path = vim.fn.stdpath 'data' .. '/lazy/lazy.nvim'
if not vim.uv.fs_stat(lazy_path) then
  local repo = 'https://github.com/folke/lazy.nvim.git'
  vim.fn.system { 'git', 'clone', '--filter=blob:none', '--branch=stable', repo, lazy_path }
end
vim.opt.rtp:prepend(lazy_path)

-- TELESCOPE SORTER ----------------------------------------------------------------------------------------------

-- Wraps a sorter to reject scattered matches. Space-separated terms must match in order, and each term's matched
-- spans must start at word boundaries, except the first, which may sit mid-word if it's 3+ chars or the whole term.
local function strict_sorter(make)
  local function boundary(s, i)
    local prev, cur = s:sub(i - 1, i - 1), s:sub(i, i)
    return i == 1 or prev:match('%W') or (prev:match('%l') and cur:match('%u'))
  end

  return function(opts)
    local sorter = make(opts)
    local score = sorter.scoring_function
    sorter.scoring_function = function(self, prompt, line, ...)
      local s = score(self, prompt, line, ...)
      if s < 0 then return s end

      local offset = 0
      for term in prompt:gmatch('%S+') do
        local pos = self:highlighter(term, line:sub(offset + 1)) or {}
        if #pos == 0 then return -1 end
        table.sort(pos)
        local first_ok = pos[3] == pos[1] + 2 or pos[#pos] == pos[1] + #pos - 1
        for i, p in ipairs(pos) do
          local starts_span = i == 1 or pos[i - 1] ~= p - 1
          if starts_span and not boundary(line, p + offset) and not (i == 1 and first_ok) then return -1 end
        end
        offset = offset + pos[#pos]
      end
      return s
    end
    return sorter
  end
end

-- PLUGIN DEFINITIONS --------------------------------------------------------------------------------------------

local plugins = {
  -- Theme
  {
    'folke/tokyonight.nvim',
    priority = 1000,
    opts = {
      on_colors = function(colors)
        colors.border = colors.white
      end,
    },
    init = function() vim.cmd.colorscheme 'tokyonight-night' end,
  },

  -- Telescope
  {
    'nvim-telescope/telescope.nvim',
    event = 'VimEnter',
    dependencies = {
      'nvim-lua/plenary.nvim',
      { 'nvim-telescope/telescope-fzf-native.nvim', build = 'make' },
      { 'nvim-telescope/telescope-ui-select.nvim' },
      { 'nvim-telescope/telescope-live-grep-args.nvim' },
      { 'rcarriga/nvim-notify' },
      { 'nvim-tree/nvim-web-devicons', enabled = true },
    },
    config = function()
      local telescope = require('telescope')
      local livegrep = require('telescope-live-grep-args.actions')
      telescope.load_extension('fzf')
      telescope.load_extension('ui-select')
      telescope.load_extension('live_grep_args')
      telescope.load_extension('notify')

      local conf = require('telescope.config').values
      telescope.setup {
        defaults = {
          file_sorter = strict_sorter(conf.file_sorter),
          generic_sorter = strict_sorter(conf.generic_sorter),
          sorting_strategy = 'ascending',
          layout_config = { prompt_position = 'top' },
          mappings = {
            i = {
              ['<Esc>'] = 'close',
              ['<C-j>'] = 'move_selection_next',
              ['<C-k>'] = 'move_selection_previous',
              ['<C-f>'] = 'results_scrolling_down',
              ['<C-b>'] = 'results_scrolling_up',
            },
          },
        },
        pickers = {
          find_files = { follow = true },
        },
      }
    end,
  },

  -- Treesitter
  {
    'nvim-treesitter/nvim-treesitter',
    dependencies = {
      { 'nvim-treesitter/nvim-treesitter-context', opts = {} },
      { 'sln-jack/nvim-treesitter-textobjects' },
    },
    lazy = false,
    build = ':TSUpdate',
    config = function()
      local ts = require('nvim-treesitter')
      ts.install({ 'bash', 'c', 'diff', 'html', 'lua', 'luadoc', 'markdown', 'markdown_inline', 'query', 'vim', 'vimdoc' })

      local function start(buf, lang)
        if pcall(vim.treesitter.start, buf, lang) and vim.treesitter.query.get(lang, 'indents') then
          vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
        end
      end

      -- Highlight and indent with treesitter wherever a parser exists, installing it on first use
      vim.api.nvim_create_autocmd('FileType', {
        callback = function(args)
          local lang = vim.treesitter.language.get_lang(args.match)
          if not lang then return end

          if vim.list_contains(ts.get_installed('parsers'), lang) then
            start(args.buf, lang)
          elseif vim.list_contains(ts.get_available(), lang) then
            ts.install(lang):await(function(err)
              if err then return end
              vim.schedule(function()
                if vim.api.nvim_buf_is_valid(args.buf) then
                  start(args.buf, lang)
                end
              end)
            end)
          end
        end,
      })

      local linewise = { ['function'] = true, class = true, block = true }
      require('nvim-treesitter-textobjects').setup({
        select = {
          lookahead = true,
          selection_modes = function(opts) return linewise[opts.query_string:match('^@(%a+)')] and 'V' or 'v' end,
        },
      })

      local select = require('nvim-treesitter-textobjects.select')
      local function map_select(keys, query)
        vim.keymap.set({ 'x', 'o' }, keys, function() select.select_textobject(query, 'textobjects') end)
      end
      for key, object in pairs({ f = 'function', s = 'class', b = 'block', c = 'call', p = 'parameter' }) do
        map_select('a' .. key, '@' .. object .. '.outer')
        map_select('i' .. key, '@' .. object .. '.inner')
      end
      for key, side in pairs({ l = 'lhs', r = 'rhs' }) do
        map_select('a' .. key, '@assignment.' .. side)
        map_select('i' .. key, '@assignment.' .. side)
      end

      local move = require('nvim-treesitter-textobjects.move')
      local moves = {
        ['f'] = '@function.outer',
        ['s'] = '@class.outer',
        ['b'] = '@block.inner',
      }
      for key, query in pairs(moves) do
        vim.keymap.set({ 'n', 'x', 'o' }, ']' .. key, function() move.goto_next_start(query, 'textobjects') end)
        vim.keymap.set({ 'n', 'x', 'o' }, '[' .. key, function() move.goto_previous_start(query, 'textobjects') end)
      end

      local swap = require('nvim-treesitter-textobjects.swap')
      vim.keymap.set('n', '\\]', function() swap.swap_next('@parameter.inner') end)
      vim.keymap.set('n', '\\[', function() swap.swap_previous('@parameter.inner') end)
    end,
  },

  -- LSP
  {
    'neovim/nvim-lspconfig',
    dependencies = {
      { 'j-hui/fidget.nvim', opts = {} },
      'saghen/blink.cmp',
      { 'saecki/live-rename.nvim', opts = { keys = { cancel = { { 'i', '<Esc>' } } } } },
    },
    config = function()
      vim.lsp.config('*', {
        capabilities = require('blink.cmp').get_lsp_capabilities(),
      })

      vim.lsp.enable('rust_analyzer')

      vim.lsp.config('clangd', {
        cmd = {
          'clangd',
          -- expand driver query to also match e.g. conda gcc
          '--query-driver=/**/g++,/**/gcc,/**/cc,/**/c++,/**/clang,/**/clang++',
          '--limit-results=1000',
          '--header-insertion=never' },
      })
      vim.lsp.enable('clangd')

      -- basedpyright only auto-detects .venv, add support for .pixi
      vim.lsp.config('basedpyright', {
        before_init = function(_, config)
          local root = config.root_dir
          if not root then return end
          local pixi_python = root .. '/.pixi/envs/default/bin/python'
          if vim.uv.fs_stat(pixi_python) then
            config.settings.python = { pythonPath = pixi_python }
          end
        end,
      })
      vim.lsp.enable('basedpyright')

      vim.lsp.enable('bashls')

      vim.lsp.config('tsgo', { cmd = { 'tsc', '--lsp', '--stdio' } })
      vim.lsp.enable('tsgo')

      vim.lsp.config('systemd_ls', { cmd = { 'systemd-lsp' } })
      vim.lsp.enable('systemd_ls')

      vim.lsp.config('lua_ls', {
        settings = {
          Lua = {
            runtime = {
              version = 'LuaJIT',
              path = { 'lua/?.lua', 'lua/?/init.lua' },
            },
            workspace = {
              checkThirdParty = false,
              library = { vim.env.VIMRUNTIME, '${3rd}/luv/library' }
            }
          }
        }
      })
      vim.lsp.enable('lua_ls')

      -- C#
      local csharp = require('csharp')
      vim.lsp.config('roslyn_ls', {
        root_dir = function(bufnr, cb)
          local project = csharp.project(vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr)))
          if project then cb(vim.fs.dirname(project)) end
        end,
        reuse_client = function(client, config)
          return csharp.join(client, csharp.project(config.root_dir))
        end,
        on_init = {
          function(client)
            local solution = _G.F.lsp.config.csharp.solution()
            if solution and vim.fn.filereadable(solution) == 1 then
              vim.notify('roslyn_ls: loading ' .. solution, vim.log.levels.INFO)
              client:notify('solution/open', {
                solution = vim.uri_from_fname(solution),
              })
              return
            end
            csharp.open(client, csharp.project(client.root_dir))
          end,
        },
        settings = {
          -- Limit diagnostics to open files to speed things up
          ['csharp|background_analysis'] = {
            dotnet_analyzer_diagnostics_scope = 'openFiles',
            dotnet_compiler_diagnostics_scope = 'openFiles',
          },
          -- Disable on screen symbol references to speed things up
          ['csharp|code_lens'] = {
            dotnet_enable_references_code_lens = false,
          },
        },
      })
      vim.lsp.enable('roslyn_ls')

      -- LSP attach hooks
      vim.api.nvim_create_autocmd('LspAttach', {
        group = vim.api.nvim_create_augroup('lsp-attach', { clear = true }),
        callback = function(event)
          local client = vim.lsp.get_client_by_id(event.data.client_id)
          local bufnr = event.buf
          local name = vim.api.nvim_buf_get_name(bufnr)
          local supports = function(method)
            return client and client.supports_method(method, { bufnr = event.buf })
          end

          local is_fake_file = name:match('^%w%a+://') ~= nil  -- diff://, git:// etc.
          if is_fake_file then
            return
          end

          -- Toggle inlay hints
          if supports(vim.lsp.protocol.Methods.textDocument_inlayHint) then
            vim.keymap.set('n', '<leader>li', function()
              vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled(event.buf), { bufnr = event.buf })
            end, { buffer = event.buf })
          end

          -- Highlight references under cursor
          if supports(vim.lsp.protocol.Methods.textDocument_documentHighlight) then
            local group = vim.api.nvim_create_augroup('lsp-highlight', { clear = false })
            vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
              group = group, buffer = event.buf, callback = vim.lsp.buf.document_highlight,
            })
            vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
              group = group, buffer = event.buf, callback = vim.lsp.buf.clear_references,
            })
          end
        end,
      })
    end,
  },
  -- DAP
  {
    'mfussenegger/nvim-dap',
    dependencies = {
      'nvim-neotest/nvim-nio',
      'rcarriga/nvim-dap-ui',
      'theHamsta/nvim-dap-virtual-text',
    },
    config = function()
      local dap = require('dap')
      local dapui = require('dapui')
      local daptext = require('nvim-dap-virtual-text')

      -- C#
      dap.adapters.netcoredbg = {
        type = 'executable',
        command = vim.fn.exepath('netcoredbg'),
        args = {'--interpreter=vscode'},
      }
      dap.configurations.cs = {
        {
          type = 'netcoredbg',
          name = 'attach',
          request = 'attach',
          processId = require('dap.utils').pick_process,
        },
      }

      dapui.setup()
      daptext.setup()

      dap.listeners.after.event_initialized['dapui_config'] = function() dapui.open() end
      dap.listeners.before.event_terminated['dapui_config'] = function() dapui.close() end
      dap.listeners.before.event_exited['dapui_config'] = function() dapui.close() end
    end,
  },

  -- Autocomplete
  {
    'saghen/blink.cmp',
    event = 'VimEnter',
    build = 'cargo build --release',
    opts = {
      signature = { enabled = true },
      fuzzy = { implementation = 'prefer_rust_with_warning', sorts = { 'exact', 'score', 'sort_text' } },
      cmdline = { enabled = false },
      sources = { default = { 'lsp', 'path' } },
      keymap = {
        preset = 'none',
        ['<tab>'] = { 'accept', 'fallback' },
        ['<Up>'] = { 'select_prev', 'fallback' },
        ['<Down>'] = { 'select_next', 'fallback' },
        ['<C-space>'] = { 'show' },
        ['<C-d>'] = { 'show_documentation' },
        ['<C-s>'] = { 'show_signature' },
        ['<C-j>'] = { 'scroll_documentation_down', 'scroll_signature_down', 'fallback' },
        ['<C-k>'] = { 'scroll_documentation_up',   'scroll_signature_up',   'fallback' },
      },
    },
  },

  -- Mini modules
  {
    'echasnovski/mini.nvim',
    config = function()
      require('mini.ai').setup { n_lines = 500 }
      require('mini.surround').setup { n_lines = 500 }
      require('mini.comment').setup {}
      require('mini.splitjoin').setup {}
      require('mini.align').setup {}
      require('mini.move').setup {
        mappings = {
          left = '<M-Left>', right = '<M-Right>', down = '<M-Down>', up = '<M-Up>',
          line_left = '<M-Left>', line_right = '<M-Right>', line_down = '<M-Down>', line_up = '<M-Up>',
        },
      }
      require('mini.operators').setup {}
    end,
  },

  -- Additional tools
  { 'mrjones2014/smart-splits.nvim', opts = {} },
  { 'NMAC427/guess-indent.nvim', opts = {} },
  { 'NotAShelf/direnv.nvim', opts = { autoload_direnv = true } },

  -- Git
  { 'lewis6991/gitsigns.nvim', opts = {} },
  {
    'sindrets/diffview.nvim',
    opts = { file_history_panel = { win_config = { position = 'left', width = 60 } } },
  },
  {
    "NeogitOrg/neogit",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "sindrets/diffview.nvim",
      "nvim-telescope/telescope.nvim",
    },
    opts = {}
  },

  -- UI
  { 'nvim-lualine/lualine.nvim', opts = { 
    options = { component_separators = '', section_separators = '' },
    sections = {
      lualine_a = { 'filename' }, lualine_b = { 'branch', 'diff', 'diagnostics' }, lualine_c = {},
      lualine_x = {}, lualine_y = { 'progress' }, lualine_z = { 'location' },
    },
    inactive_sections = {
      lualine_a = {}, lualine_b = {}, lualine_c = { 'filename' },
      lualine_x = { 'location' }, lualine_y = {}, lualine_z = {},
    },
  }},
  { 'folke/which-key.nvim', event = 'VimEnter', opts = { delay = 500, icons = { mappings = true } } },
  { 'folke/todo-comments.nvim', event = 'VimEnter', dependencies = 'nvim-lua/plenary.nvim', opts = { signs = false } },
  { 'nvim-tree/nvim-tree.lua', opts = { 
    disable_netrw = false,
    hijack_netrw = false,
    filters = { dotfiles = true },
  } },
  { 'mikavilpas/yazi.nvim', event = 'VeryLazy', dependencies = { 'nvim-lua/plenary.nvim' }, opts = {} },
  {
    'rcarriga/nvim-notify',
    event = 'VeryLazy',
    config = function()
      local notify = require('notify')
      notify.setup {
        render = 'wrapped-compact',
        stages = 'slide',
        timeout = 2000,
        background_colour = 'None',
      }
      vim.notify = notify
    end,
  },
  {
    'christoomey/vim-tmux-navigator',
    options = {},
  }
}

-- VIM OPTIONS ---------------------------------------------------------------------------------------------------

M.setup_vim = function()
  vim.g.mapleader = ' '
  vim.g.maplocalleader = ' '

  -- Behavior
  vim.o.mouse = 'a'                   -- Enable mouse input
  vim.o.undofile = true                -- Save undo history
  vim.o.ignorecase = true              -- Case-insensitive search unless...
  vim.o.smartcase = true               -- ...query includes capital letters
  vim.o.inccommand = 'split'           -- Live preview of substitutions
  vim.o.breakindent = true             -- Preserve indentation on wrapped lines
  vim.o.confirm = true                 -- Ask to save instead of failing on :q
  vim.o.updatetime = 250               -- Faster LSP diagnostics
  vim.o.timeoutlen = 300               -- Decrease mapped sequence wait time
  vim.o.wildmenu = true                -- Enhanced command-line completion
  vim.o.wildmode = 'longest:list,full' -- Complete longest match, list all, then cycle

  -- Display
  vim.o.number = true                  -- Show line numbers
  vim.o.cursorline = true              -- Highlight line the cursor is on
  vim.o.scrolloff = 10                 -- Lines to keep above/below cursor
  vim.o.signcolumn = 'yes'             -- Keep left gutter always visible
  vim.o.list = true                    -- Show certain whitespace characters
  vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
  vim.o.laststatus = 3                 -- Display border below statusline for better visibility
  vim.o.showmode = false               -- Don't show mode (already in statusline)
  vim.o.splitbelow = true              -- Splits open down and right
  vim.o.splitright = true
  vim.opt.title = true                 -- Display cwd in window title
  vim.opt.titlestring = vim.fs.basename(vim.fn.getcwd())

  -- Cursor style and behavior
  vim.opt.guicursor = { 
    'n-v-c:block',                     -- Normal/visual/command: block cursor
    'i-ci-ve:ver25',                   -- Insert/command-insert/visual-exclude: thin vertical bar
    'r-cr:hor20',                      -- Replace/command-replace: horizontal bar
    'o:hor50',                         -- Operator-pending: thicker horizontal bar
    'a:blinkwait500-blinkoff250-blinkon250'  -- All modes: blink after 500ms inactivity
  }

  -- Relative line numbers in normal mode, absolute in insert mode
  vim.api.nvim_create_autocmd({ 'InsertLeave', 'BufEnter', 'WinEnter', 'FocusGained' }, {
    callback = function()
      if vim.api.nvim_get_mode().mode ~= 'i' then
        vim.wo.relativenumber = true
      end
    end,
  })
  vim.api.nvim_create_autocmd({ 'InsertEnter', 'BufLeave', 'WinLeave', 'FocusLost' }, {
    callback = function()
      vim.wo.relativenumber = false
    end,
  })

  -- Indentation
  vim.o.shiftwidth = 4                 -- Default indent size
  vim.o.tabstop = 4                    -- Tab width
  vim.o.expandtab = true               -- Use spaces instead of tabs

  -- Jinja filetype comes from the inner extension (app.yaml.j2 -> yaml.jinja)
  local function jinja(path, bufnr)
    local base = vim.filetype.match({ buf = bufnr, filename = (path:gsub('%.%w+$', '')) })
    return base and (base .. '.jinja') or 'jinja'
  end
  -- Filetypes
  vim.filetype.add({
    extension = {
      j2 = jinja, jinja = jinja, jinja2 = jinja,
      service = 'systemd', socket = 'systemd', timer = 'systemd', target = 'systemd', slice = 'systemd',
    },
  })

  -- Clipboard (schedule to avoid startup delay)
  vim.schedule(function()
    if vim.env.SSH_TTY then
      -- In SSH, force osc52
      vim.g.clipboard = 'osc52'
    else
      -- Otherwise, let vim autodetect (xclip, pbcopy, etc)
    end
    vim.o.clipboard = 'unnamedplus'
  end)

  -- Highlight on yank
  vim.api.nvim_create_autocmd('TextYankPost', {
    callback = function() vim.hl.on_yank() end,
  })

  -- Restore cursor position when reopening files (mark ")
  vim.api.nvim_create_autocmd('BufReadPost', {
    callback = function()
      if vim.tbl_contains({ 'gitcommit', 'gitrebase', 'help' }, vim.bo.filetype) then
        return
      end
      vim.cmd 'silent! normal! g`"zz'
    end,
  })

  -- Diagnostic configuration
  vim.diagnostic.config({
    float = {
      close_events = { "CursorMoved", "InsertEnter", "BufLeave", "WinLeave" },
    },
    severity_sort = true,              -- Sort diagnostics by severity
    signs = {
      text = {
        [vim.diagnostic.severity.ERROR] = '',
        [vim.diagnostic.severity.WARN] = '',
        [vim.diagnostic.severity.INFO] = '',
      }
    }
  })

  -- Generate nice visual divider comment
  vim.api.nvim_create_user_command('Divider', function(opts)
    local comment = vim.bo.commentstring or '//'
    comment = comment:match '^[^%s]+' or comment
    local title = ' ' .. opts.args .. ' '
    local pre_pad = 6
    local post_pad = 110 - pre_pad - #title - #comment
    local divider = comment .. string.rep('-', pre_pad) .. title .. string.rep('-', post_pad)
    vim.api.nvim_put({ divider }, 'l', true, true)
  end, { nargs = 1 })

  -- Full OLED black bg everywhere
  vim.api.nvim_create_autocmd('ColorScheme', {
    callback = function()
      local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
      local fg = normal.fg
      local function paint_it_black(group)
        vim.api.nvim_set_hl(0, group, { fg = fg, bg = "black" })
      end
      paint_it_black("Normal")
      paint_it_black("NormalNC")
      paint_it_black("NormalFloat")
      paint_it_black("FloatBorder")
      paint_it_black("SignColumn")
      paint_it_black("EndOfBuffer")
      paint_it_black("StatusLine")
      paint_it_black("StatusLineNC")
      paint_it_black("WinSeparator")

      -- Highlight global-scope variables in a distinct color (bold parameter orange)
      local param = vim.api.nvim_get_hl(0, { name = "@variable.parameter", link = false }).fg
      vim.api.nvim_set_hl(0, "@lsp.typemod.variable.globalScope", { fg = param, bold = true })

      -- Telescope match highlight as background only, so colored entries keep their fg
      local visual = vim.api.nvim_get_hl(0, { name = "Visual", link = false }).bg
      vim.api.nvim_set_hl(0, "TelescopeMatching", { bg = visual, bold = true })
    end,
  })

  -- Neovide tweaks
  if vim.g.neovide then
    vim.g.neovide_opacity = 0.80
    vim.g.neovide_window_blurred = true
    vim.g.neovide_position_animation_length = 0.03
    vim.g.neovide_scroll_animation_length = 0.15
    vim.g.neovide_cursor_animation_length = 0.03
    vim.g.neovide_cursor_smooth_blink = true
    vim.g.neovide_cursor_trail_size = 0.35
    vim.g.neovide_input_macos_option_key_is_meta = 'only_left'
    vim.g.neovide_refresh_rate = 240
    vim.g.neovide_refresh_rate_idle = 10
  end
end

-- CUSTOM LANGUAGES ----------------------------------------------------------------------------------------------

-- Tree-sitter grammars in config/nvim/treesitter/ as <lang>.<ext>.so + <lang>.<ext>.scm.
-- e.g. zen-gram.zg.so registers language 'zen-gram' for *.zg, exporting tree_sitter_zen_gram.
M.setup_languages = function()
  local dir = vim.fn.stdpath('config') .. '/treesitter'
  for _, so in ipairs(vim.fn.glob(dir .. '/*.so', false, true)) do
    local stem = vim.fn.fnamemodify(so, ':t:r')
    local lang, ext = stem:match('^(.+)%.([^%.]+)$')
    if lang and ext then
      vim.treesitter.language.add(lang, { path = so, symbol_name = (lang:gsub('-', '_')) })
      local scm = io.open(dir .. '/' .. stem .. '.scm')
      if scm then
        vim.treesitter.query.set(lang, 'highlights', scm:read('*a'))
        scm:close()
      end
      vim.filetype.add({ pattern = { ['.+%.' .. ext] = lang } })
      vim.api.nvim_create_autocmd('FileType', {
        pattern = lang,
        callback = function(args) vim.treesitter.start(args.buf, lang) end,
      })
    end
  end
end

-- MAIN SETUP ----------------------------------------------------------------------------------------------------

M.setup = function()
  M.setup_vim()
  M.setup_languages()
  require('lazy').setup(plugins)
  require('difft_overlay').setup()
end

return M
