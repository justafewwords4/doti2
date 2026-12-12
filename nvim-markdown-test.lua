-- ============================================================================
-- Configuración temporal y aislada de Neovim para Markdown + Base de Conocimiento
-- ============================================================================
-- NO modifica tu configuración actual ni tus plugins instalados.
-- Todo (lazy.nvim, plugins, lockfile, cache, shada) se guarda en:
--   ~/.local/share/nvim-markdown-test
--
-- Cómo probarla:
--   1) Con un wiki de prueba temporal (se crea automáticamente en ~/wiki-prueba):
--        nvim -u ~/nvim-markdown-test.lua ~/wiki-prueba/Inicio.md
--
--   2) Apuntando a una carpeta tuya de notas existente:
--        WIKI_DIR=~/mis-notas nvim -u ~/nvim-markdown-test.lua
--
-- Cómo limpiar todo después de probar:
--   rm -rf ~/.local/share/nvim-markdown-test ~/nvim-markdown-test.lua ~/wiki-prueba
-- ============================================================================

-- 1. Aislamiento total de rutas XDG y runtimepath ----------------------------
local sandbox = vim.fn.expand("~/.local/share/nvim-markdown-test")
vim.env.XDG_CONFIG_HOME = sandbox .. "/config"
vim.env.XDG_DATA_HOME = sandbox .. "/data"
vim.env.XDG_STATE_HOME = sandbox .. "/state"
vim.env.XDG_CACHE_HOME = sandbox .. "/cache"

-- Evitar cargar cualquier archivo o plugin de tu configuración habitual
vim.opt.runtimepath:remove(vim.fn.expand("~/.config/nvim"))
vim.opt.runtimepath:remove(vim.fn.expand("~/.config/nvim/after"))
vim.opt.runtimepath:remove(vim.fn.expand("~/.local/share/nvim/site"))
vim.opt.runtimepath:remove(vim.fn.expand("~/.local/share/nvim/site/after"))
vim.opt.shadafile = sandbox .. "/state/shada/main.shada"

vim.fn.mkdir(sandbox .. "/state/shada", "p")

-- Carpeta del wiki (usa WIKI_DIR si está definida; si no, ~/wiki-prueba)
local wiki_dir = vim.fn.expand(vim.env.WIKI_DIR or "~/wiki-prueba")
if vim.fn.isdirectory(wiki_dir) == 0 then
  vim.fn.mkdir(wiki_dir, "p")
  vim.fn.mkdir(wiki_dir .. "/assets", "p")
  vim.fn.mkdir(wiki_dir .. "/plantillas", "p")
  vim.fn.mkdir(wiki_dir .. "/diario", "p")

  -- Crear una nota inicial solo si estamos creando el wiki de prueba por primera vez
  if not vim.env.WIKI_DIR then
    local inicio = wiki_dir .. "/Inicio.md"
    if vim.fn.filereadable(inicio) == 0 then
      vim.fn.writefile({
        "---",
        "id: Inicio",
        "tags:",
        "  - wiki",
        "  - inicio",
        "---",
        "",
        "# Bienvenido a tu Wiki de Prueba",
        "",
        "> [!TIP]",
        "> Pulsa `<Espacio>` y espera un segundo para ver todos los atajos con **which-key**.",
        "",
        "## Qué puedes probar aquí",
        "",
        "- [x] **Renderizado limpio**: mueve el cursor sobre esta línea para ver el *anti-conceal*.",
        "- [ ] **Listas sin esfuerzo**: pulsa `o` al final de esta línea para continuar el checklist.",
        "- [ ] **Checkbox rápido**: pulsa `<Espacio>x` sobre esta línea para marcarla.",
        "- [ ] **Wikilinks**: escribe `[[` para autocompletar o crea un enlace como [[Segunda Nota]] y síguelo con `<Espacio>of`.",
        "- [ ] **Imágenes**: copia una imagen al portapapeles y pulsa `<Espacio>mp` para pegarla y verla en la terminal.",
        "- [ ] **Modo Zen**: pulsa `<Espacio>z` para lectura/escritura sin distracciones.",
        "",
        "## Tabla de ejemplo",
        "",
        "| Atajo | Acción |",
        "| --- | --- |",
        "| `<Espacio>oo` | Cambiar o buscar nota |",
        "| `<Espacio>os` | Buscar texto en todo el wiki |",
        "| `<Espacio>on` | Crear nueva nota |",
        "| `<Espacio>ob` | Ver backlinks de la nota actual |",
        "| `<Espacio>e` | Explorador de archivos |",
      }, inicio)
    end
  end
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

-- 3. Bootstrap de lazy.nvim en el directorio aislado -------------------------
local lazypath = sandbox .. "/data/lazy/lazy.nvim"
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
  root = sandbox .. "/data/lazy",
  lockfile = sandbox .. "/lazy-lock.json",
  state = sandbox .. "/state/lazy/state.json",
  pkg = { cache = sandbox .. "/state/lazy/pkg-cache.lua" },
  readme = { root = sandbox .. "/state/lazy/readme" },
  checker = { enabled = false },
  change_detection = { enabled = false },

  spec = {
    -- Esquema de color con buen soporte para encabezados y callouts Markdown
    {
      "folke/tokyonight.nvim",
      lazy = false,
      priority = 1000,
      opts = { style = "night" },
      config = function(_, opts)
        require("tokyonight").setup(opts)
        vim.cmd.colorscheme("tokyonight")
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
        terminal = { enabled = true },
      },
      keys = {
        { "<leader>e", function() Snacks.explorer({ cwd = wiki_dir }) end, desc = "Explorador del Wiki" },
        { "<leader>ff", function() Snacks.picker.files({ cwd = wiki_dir }) end, desc = "Buscar archivos en el Wiki" },
        { "<leader>fg", function() Snacks.picker.grep({ cwd = wiki_dir }) end, desc = "Buscar texto (grep) en el Wiki" },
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
          dir_path = "assets",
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
          folder = "diario",
          date_format = "%Y-%m-%d",
        },

        templates = {
          folder = "plantillas",
          date_format = "%Y-%m-%d",
          time_format = "%H:%M",
        },

        attachments = {
          folder = "assets",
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
