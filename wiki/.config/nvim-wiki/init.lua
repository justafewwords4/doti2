-- ============================================================================
-- Configuración aislada de Neovim para Markdown + Base de Conocimiento (wiki)
-- ============================================================================
-- Se lanza con el comando `wiki` usando NVIM_APPNAME=nvim-wiki, por lo que no
-- modifica tu configuración habitual de Neovim ni sus plugins.
--
-- Instalación con GNU Stow desde ~/doti2:
--   stow wiki
--
-- Carpeta de notas por defecto:
--   ~/zettelkasten (puedes sobreescribirla con WIKI_DIR=~/otra-carpeta wiki)
-- ============================================================================

-- 1. Carpeta del wiki --------------------------------------------------------
local wiki_dir = vim.fn.expand(vim.env.WIKI_DIR or "~/zettelkasten")
if vim.fn.isdirectory(wiki_dir) == 0 then
  vim.fn.mkdir(wiki_dir, "p")
end

-- 2. Opciones base de Neovim -------------------------------------------------
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

vim.opt.termguicolors = true
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.signcolumn = "yes"
vim.opt.clipboard = "unnamedplus"
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.undofile = true
vim.opt.updatetime = 250
vim.opt.scrolloff = 6

-- Atajos generales en modo normal
vim.keymap.set("n", "sv", "<C-w>v", { desc = "Abrir panel vertical" })
vim.keymap.set("n", "so", "<C-w>s", { desc = "Abrir panel horizontal" })
vim.keymap.set("n", "ss", "<cmd>w<cr>", { desc = "Guardar archivo" })
vim.keymap.set("n", "sl", "<C-w>l", { desc = "Ir al panel derecho" })
vim.keymap.set("n", "sh", "<C-w>h", { desc = "Ir al panel izquierdo" })
vim.keymap.set("n", "sj", "<C-w>j", { desc = "Ir al panel inferior" })
vim.keymap.set("n", "sk", "<C-w>k", { desc = "Ir al panel superior" })
vim.keymap.set("n", "sd", "<cmd>bdelete<cr>", { desc = "Borrar buffer actual" })
vim.keymap.set("n", "<leader>qq", "<cmd>qa<cr>", { desc = "Salir de Neovim" })
vim.keymap.set("n", "<leader>h", function()
  for _, name in ipairs({ "inicio.md", "Inicio.md", "index.md" }) do
    local path = vim.fs.joinpath(wiki_dir, name)
    if (vim.uv or vim.loop).fs_stat(path) then
      vim.cmd.edit(vim.fn.fnameescape(path))
      return
    end
  end
  vim.notify("No se encontró inicio.md, Inicio.md ni index.md en " .. wiki_dir, vim.log.levels.WARN)
end, { desc = "Ir al inicio del Wiki" })

-- Ajustes específicos para lectura y escritura cómoda en Markdown
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "markdown" },
  callback = function(ev)
    -- Usa los parsers nativos de Neovim (markdown / markdown_inline)
    pcall(vim.treesitter.start, ev.buf, "markdown")

    vim.opt_local.wrap = true
    vim.opt_local.linebreak = true
    vim.opt_local.breakindent = true
    vim.opt_local.conceallevel = 2
    vim.opt_local.spelllang = { "es", "en" }

    -- Moverse por líneas visuales cuando hay wrap
    vim.keymap.set({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { buffer = ev.buf, expr = true, silent = true })
    vim.keymap.set({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { buffer = ev.buf, expr = true, silent = true })

    -- Alternar corrector ortográfico (es/en)
    vim.keymap.set("n", "<leader>ms", function()
      vim.opt_local.spell = not vim.opt_local.spell:get()
      vim.notify("Ortografía: " .. (vim.opt_local.spell:get() and "ON (es, en)" or "OFF"))
    end, { buffer = ev.buf, desc = "Alternar ortografía (es/en)" })
  end,
})

-- 3. Bootstrap de lazy.nvim en stdpath("data") de nvim-wiki ------------------
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local out = vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "--branch=stable",
    "https://github.com/folke/lazy.nvim.git",
    lazypath,
  })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Error clonando lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
    }, true, {})
    return
  end
end
vim.opt.runtimepath:prepend(lazypath)

-- 4. Plugins -----------------------------------------------------------------
require("lazy").setup({
  lockfile = vim.fn.stdpath("data") .. "/lazy-lock.json",
  checker = { enabled = false },
  change_detection = { enabled = false },

  spec = {
    -- Esquema de color oscuro con buen contraste entre paneles, terminal y Markdown
    {
      "catppuccin/nvim",
      name = "catppuccin",
      lazy = false,
      priority = 1000,
      opts = {
        flavour = "mocha",
        term_colors = true,
        dim_inactive = {
          enabled = true,
          shade = "dark",
          percentage = 0.25,
        },
        integrations = {
          blink_cmp = true,
          mini = { enabled = true },
          render_markdown = true,
          snacks = { enabled = true },
          treesitter = true,
          which_key = true,
        },
        custom_highlights = function(colors)
          return {
            -- Separadores visibles entre paneles verticales y horizontales
            WinSeparator = { fg = colors.surface2, bold = true },
            SnacksWinSeparator = { fg = colors.surface2, bold = true },

            -- Barra de estado diferenciada entre panel activo e inactivo
            StatusLine = { fg = colors.text, bg = colors.surface0 },
            StatusLineNC = { fg = colors.overlay1, bg = colors.mantle },

            -- Ventanas flotantes con borde nítido
            NormalFloat = { fg = colors.text, bg = colors.mantle },
            FloatBorder = { fg = colors.blue, bg = colors.mantle },

            -- Terminal (<C-t>) sobre fondo más profundo (crust) y cabecera marcada
            SnacksTerminalNormal = { fg = colors.text, bg = colors.crust },
            SnacksTerminalNormalNC = { fg = colors.subtext0, bg = colors.crust },
            SnacksTerminalWinBar = { fg = colors.blue, bg = colors.surface0, bold = true },
            SnacksTerminalWinBarNC = { fg = colors.overlay1, bg = colors.mantle },
          }
        end,
      },
      config = function(_, opts)
        require("catppuccin").setup(opts)
        vim.cmd.colorscheme("catppuccin")
      end,
    },

    -- Iconos ligeros usados por render-markdown, snacks y which-key
    {
      "echasnovski/mini.icons",
      version = false,
      opts = {},
    },

    -- Guía interactiva de atajos al pulsar <Espacio>
    {
      "folke/which-key.nvim",
      event = "VeryLazy",
      opts = {
        spec = {
          { "<leader>o", group = "Wiki / Obsidian" },
          { "<leader>m", group = "Markdown" },
          { "<leader>f", group = "Buscar" },
          { "<leader>b", group = "Buffers" },
          { "<leader>g", group = "Git" },
          { "<leader>q", group = "Salir" },
          { "s", group = "Paneles / Archivo" },
        },
      },
    },

    -- ========================================================================
    -- REQ 1: Lectura y escritura limpias dentro de Neovim
    -- ========================================================================
    {
      "MeanderingProgrammer/render-markdown.nvim",
      ft = { "markdown" },
      dependencies = { "echasnovski/mini.icons" },
      opts = {
        completions = {
          blink = { enabled = true },
        },
        anti_conceal = {
          enabled = true, -- Muestra el texto crudo solo en la línea donde está el cursor
        },
        heading = {
          sign = false,
          border = false,
        },
        code = {
          sign = false,
          width = "block",
          right_pad = 2,
        },
        checkbox = {
          enabled = true,
        },
        pipe_table = {
          preset = "round",
        },
      },
      keys = {
        { "<leader>mr", "<cmd>RenderMarkdown toggle<cr>", desc = "Alternar renderizado Markdown" },
      },
    },

    -- ========================================================================
    -- REQ 2: Editar listas (y tablas) sin esfuerzo
    -- ========================================================================
    {
      "bullets-vim/bullets.vim",
      ft = { "markdown", "text", "gitcommit" },
      init = function()
        vim.g.bullets_enabled_file_types = { "markdown", "text", "gitcommit" }
        vim.g.bullets_enable_in_empty_buffers = 0
        vim.g.bullets_set_mappings = 1
        vim.g.bullets_checkbox_markers = " .oOX"
        vim.g.bullets_renumber_on_change = 1
      end,
    },

    {
      "Kicamon/markdown-table-mode.nvim",
      ft = { "markdown" },
      opts = {},
      keys = {
        { "<leader>mt", "<cmd>Mtm<cr>", desc = "Alternar formateo automático de tablas" },
      },
    },

    -- ========================================================================
    -- REQ 3: Ver imágenes en la terminal + Búsqueda rápida + Modo Zen
    -- ========================================================================
    {
      "folke/snacks.nvim",
      priority = 1000,
      lazy = false,
      opts = {
        image = {
          enabled = true,
          img_dirs = { "00-assets", "assets", "img", "images" },
          doc = {
            inline = true, -- Renderiza imágenes inline en Markdown (Kitty/Ghostty/WezTerm)
            float = true, -- Vista flotante al pasar el cursor si no cabe inline
            max_width = 80,
            max_height = 40,
          },
        },
        picker = { enabled = true },
        explorer = { enabled = true, replace_netrw = false },
        zen = { enabled = true },
        terminal = {
          enabled = true,
          win = {
            wo = {
              winhighlight = "Normal:SnacksTerminalNormal,NormalNC:SnacksTerminalNormalNC,WinBar:SnacksTerminalWinBar,WinBarNC:SnacksTerminalWinBarNC,FloatTitle:SnacksTitle,FloatFooter:SnacksFooter,WinSeparator:SnacksWinSeparator",
            },
          },
        },
        lazygit = { enabled = true },
      },
      keys = {
        { "<leader>e", function() Snacks.explorer({ cwd = wiki_dir }) end, desc = "Explorador del Wiki" },
        { "<leader>ff", function() Snacks.picker.files({ cwd = wiki_dir }) end, desc = "Buscar archivos en el Wiki" },
        { "<leader>fg", function() Snacks.picker.grep({ cwd = wiki_dir }) end, desc = "Buscar texto (grep) en el Wiki" },
        { "<leader>bb", function() Snacks.picker.buffers() end, desc = "Ver buffers abiertos" },
        { "<leader>gg", function() Snacks.lazygit() end, desc = "Abrir LazyGit" },
        { "<leader>z", function() Snacks.zen() end, desc = "Modo Zen (lectura/escritura)" },
        { "<c-t>", function() Snacks.terminal.toggle() end, mode = { "n", "t" }, desc = "Abrir/cerrar terminal" },
      },
    },

    -- Explorador de archivos como buffer editable (abrir con `-`)
    {
      "stevearc/oil.nvim",
      lazy = false,
      dependencies = { "echasnovski/mini.icons" },
      opts = {},
      keys = {
        { "-", "<cmd>Oil<cr>", mode = "n", desc = "Abrir directorio padre (Oil)" },
      },
    },

    -- Pegar imágenes desde el portapapeles directamente como enlace Markdown
    {
      "HakonHarnes/img-clip.nvim",
      ft = { "markdown" },
      opts = {
        default = {
          dir_path = "00-assets",
          file_name = "%Y-%m-%d-%H-%M-%S",
          prompt_for_file_name = true,
          embed_image_as_base64 = false,
          drag_and_drop = { insert_mode = true },
        },
      },
      keys = {
        { "<leader>mp", "<cmd>PasteImage<cr>", desc = "Pegar imagen del portapapeles" },
      },
    },

    -- ========================================================================
    -- REQ 4: Gestión de notas enlazadas (Wiki) + Autocompletado de [[links]]
    -- ========================================================================
    {
      "saghen/blink.cmp",
      version = "1.*",
      opts = {
        keymap = { preset = "default" },
        appearance = { nerd_font_variant = "mono" },
        completion = { documentation = { auto_show = true } },
        sources = {
          default = { "lsp", "path", "snippets", "buffer" },
          per_filetype = {
            markdown = { "lsp", "path", "buffer" },
          },
        },
      },
    },

    {
      "obsidian-nvim/obsidian.nvim",
      version = "*",
      ft = "markdown",
      dependencies = {
        "folke/snacks.nvim",
        "saghen/blink.cmp",
      },
      opts = {
        legacy_commands = false,

        workspaces = {
          {
            name = "wiki",
            path = wiki_dir,
          },
        },

        -- Desactivamos la UI de obsidian.nvim para evitar conflictos con render-markdown.nvim
        ui = {
          enable = false,
        },

        picker = {
          name = "snacks.picker",
        },

        completion = {
          min_chars = 2,
        },

        daily_notes = {
          folder = "00-diario",
          date_format = "%Y-%m-%d",
        },

        templates = {
          folder = "00-plantillas",
          date_format = "%Y-%m-%d",
          time_format = "%H:%M",
        },

        attachments = {
          folder = "00-assets",
        },

        -- Usa nombres legibles para nuevas notas en lugar de IDs numéricos
        note_id_func = function(title)
          if title ~= nil then
            return title:gsub(" ", "-"):gsub("[^A-Za-z0-9%-_áéíóúÁÉÍÓÚñÑ]", "")
          end
          return tostring(os.time())
        end,
      },
      keys = {
        { "<leader><leader>", "<cmd>Obsidian quick_switch<cr>", desc = "Abrir / cambiar nota" },
        { "<leader>oo", "<cmd>Obsidian quick_switch<cr>", desc = "Abrir / cambiar nota" },
        { "<leader>os", "<cmd>Obsidian search<cr>", desc = "Buscar texto en notas" },
        { "<leader>on", "<cmd>Obsidian new<cr>", desc = "Nueva nota" },
        {
          "<leader>oi",
          function()
            local inbox_dir = vim.fn.isdirectory(vim.fs.joinpath(wiki_dir, "00-inbox")) == 1 and "00-inbox"
              or (vim.fn.isdirectory(vim.fs.joinpath(wiki_dir, "inbox")) == 1 and "inbox" or "00-inbox")
            vim.ui.input({ prompt = "Nueva nota en " .. inbox_dir .. ": " }, function(input)
              if not input then
                return
              end
              local Note = require("obsidian.note")
              local id = input ~= "" and input or nil
              local note = Note.create({ id = id, dir = inbox_dir, template = Obsidian.opts.note.template })
              note:write()
              note:open({ sync = true })
            end)
          end,
          desc = "Nueva nota en inbox",
        },
        { "<leader>od", "<cmd>Obsidian today<cr>", desc = "Nota de hoy" },
        { "<leader>ob", "<cmd>Obsidian backlinks<cr>", desc = "Ver backlinks" },
        { "<leader>ol", "<cmd>Obsidian links<cr>", desc = "Ver enlaces de esta nota" },
        { "<leader>ot", "<cmd>Obsidian tags<cr>", desc = "Explorar etiquetas (#tags)" },
        { "<leader>oc", "<cmd>Obsidian toc<cr>", desc = "Tabla de contenidos" },
        { "<leader>or", "<cmd>Obsidian rename<cr>", desc = "Renombrar nota (actualiza enlaces)" },
        { "<leader>of", "<cmd>Obsidian follow_link<cr>", desc = "Seguir enlace bajo el cursor" },
      },
    },
  },
})
