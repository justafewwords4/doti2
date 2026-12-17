-- ============================================================================
-- Configuración aislada de Neovim para Markdown + Base de Conocimiento (wiki)
-- ============================================================================
-- Se lanza con el comando `wiki` usando NVIM_APPNAME=nvim-wiki, por lo que no
-- modifica tu configuración habitual de Neovim ni sus plugins.
--
-- Instalación con GNU Stow (Linux/macOS/WSL) desde ~/doti2:
--   stow wiki
--
-- Instalación en Windows (Git Bash / PowerShell / CMD) desde ~/doti2:
--   ./wiki/windows/install.cmd
--   (para desinstalar: ./wiki/windows/install.cmd -Uninstall)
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

-- Auto-capitalización inteligente en Markdown (inicio de línea, tras . ? !, ¿ ¡ y listas)
local function in_frontmatter(bufnr, row)
  if vim.api.nvim_buf_get_lines(bufnr, 0, 1, false)[1] ~= "---" then
    return false
  end
  if row == 1 then
    return true
  end
  local lines = vim.api.nvim_buf_get_lines(bufnr, 1, row, false)
  for i = 1, #lines - 1 do
    if lines[i]:match("^%-%-%-%s*$") or lines[i]:match("^%.%.%.%s*$") then
      return false
    end
  end
  return true
end

local function in_fenced_code_block(bufnr, row)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, row - 1, false)
  local fence_char, fence_len = nil, 0
  for _, l in ipairs(lines) do
    local marker = l:match("^%s*(```+)") or l:match("^%s*(~~~+)")
    if marker then
      local ch = marker:sub(1, 1)
      if not fence_char then
        fence_char, fence_len = ch, #marker
      elseif ch == fence_char and #marker >= fence_len and l:match("^%s*" .. ch .. "+%s*$") then
        fence_char, fence_len = nil, 0
      end
    end
  end
  return fence_char ~= nil
end

local function should_auto_capitalize(bufnr, row, col)
  if in_frontmatter(bufnr, row) or in_fenced_code_block(bufnr, row) then
    return false
  end

  local line = vim.api.nvim_buf_get_lines(bufnr, row - 1, row, false)[1] or ""
  local before = line:sub(1, col)

  -- No capitalizar dentro de código inline (`...`)
  local _, backticks = before:gsub("`", "")
  if backticks % 2 == 1 then
    return false
  end

  -- Quitar signos de apertura en español (¿ / ¡) justo antes del cursor
  local ctx = before:gsub("¿$", ""):gsub("¡$", "")

  -- Quitar prefijo de cita (> ) si existe para soportar citas y listas dentro de citas
  local trimmed = ctx:gsub("^%s*>+%s+", "")

  -- 1. Inicio de línea (vacía o solo indentación, o inicio de cita)
  if trimmed:match("^%s*$") then
    return true
  end

  -- 2. Encabezados Markdown (# Título)
  if trimmed:match("^%s*#+%s+$") then
    return true
  end

  -- 3. Listas (- , * , + , checkboxes - [ ] , y listas numeradas 1. / 1) )
  if
    trimmed:match("^%s*[-*+]%s+$")
    or trimmed:match("^%s*[-*+]%s+%[.%]%s+$")
    or trimmed:match("^%s*%d+[.)]%s+$")
  then
    return true
  end

  -- 4. Después de punto, signo de interrogación o exclamación seguido de espacio
  if ctx:match('[%.?!]["\')%]]?%s+$') then
    return true
  end

  return false
end

local export_markdown_to_pdf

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
    vim.opt_local.textwidth = 80
    vim.opt_local.formatoptions:remove("t") -- Solo ajusta a 80 columnas al usar gq/gw

    -- Moverse por líneas visuales cuando hay wrap
    vim.keymap.set({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { buffer = ev.buf, expr = true, silent = true })
    vim.keymap.set({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { buffer = ev.buf, expr = true, silent = true })

    -- Alternar corrector ortográfico (es/en)
    vim.keymap.set("n", "<leader>ms", function()
      vim.opt_local.spell = not vim.opt_local.spell:get()
      vim.notify("Ortografía: " .. (vim.opt_local.spell:get() and "ON (es, en)" or "OFF"))
    end, { buffer = ev.buf, desc = "Alternar ortografía (es/en)" })

    -- Auto-capitalización al escribir en modo inserción
    if vim.b[ev.buf].auto_capitalize == nil then
      vim.b[ev.buf].auto_capitalize = true
    end

    local cap_group = vim.api.nvim_create_augroup("WikiAutoCapitalize_" .. ev.buf, { clear = true })
    vim.api.nvim_create_autocmd("InsertCharPre", {
      group = cap_group,
      buffer = ev.buf,
      callback = function()
        if not vim.b[ev.buf].auto_capitalize then
          return
        end
        local ch = vim.v.char
        if not ch or ch == "" then
          return
        end
        local upper = vim.fn.toupper(ch)
        if ch == upper or vim.fn.tolower(ch) ~= ch then
          return
        end
        local row, col = unpack(vim.api.nvim_win_get_cursor(0))
        if should_auto_capitalize(ev.buf, row, col) then
          vim.v.char = upper
        end
      end,
    })

    vim.keymap.set("n", "<leader>mc", function()
      vim.b[ev.buf].auto_capitalize = not vim.b[ev.buf].auto_capitalize
      vim.notify("Auto-mayúsculas: " .. (vim.b[ev.buf].auto_capitalize and "ON" or "OFF"))
    end, { buffer = ev.buf, desc = "Alternar auto-mayúsculas" })

    vim.keymap.set("n", "<leader>me", function()
      export_markdown_to_pdf({ selection = false })
    end, { buffer = ev.buf, desc = "Exportar a PDF (Carta / Teléfono)" })

    vim.keymap.set("x", "<leader>me", function()
      export_markdown_to_pdf({ selection = true })
    end, { buffer = ev.buf, desc = "Exportar selección a PDF (Carta / Teléfono)" })

    vim.api.nvim_buf_create_user_command(ev.buf, "ExportPdf", function(cmd_opts)
      if cmd_opts.range == 2 then
        export_markdown_to_pdf({ selection = true, line1 = cmd_opts.line1, line2 = cmd_opts.line2 })
      else
        export_markdown_to_pdf({ selection = false })
      end
    end, { range = true, desc = "Exportar nota o selección a PDF (Carta / Teléfono)" })
  end,
})

-- Sugerir e insertar enlaces relacionados en la sección "## Enlaces relacionados"
local function normalize_link_target(target, base_rel_dir)
  if not target or target == "" then
    return nil
  end
  local clean = vim.trim(target):gsub("%.md$", "")
  if vim.startswith(clean, "./") then
    local sub = clean:sub(3)
    clean = (base_rel_dir and base_rel_dir ~= "" and base_rel_dir ~= ".") and (base_rel_dir .. "/" .. sub) or sub
  end
  return vim.fs.normalize(clean):lower()
end

local function insert_related_links()
  local bufnr = vim.api.nvim_get_current_buf()
  local api = require("obsidian.api")
  local cache = require("obsidian.cache")
  local fs_util = require("obsidian.util.fs")
  local Note = require("obsidian.note")
  local picker = require("obsidian.picker")

  local line_count = vim.api.nvim_buf_line_count(bufnr)
  local note = api.current_note(bufnr, { max_lines = line_count })
  if not note or not note.path then
    vim.notify("No estás dentro de una nota del wiki", vim.log.levels.WARN)
    return
  end

  if not cache.is_enabled() then
    vim.notify("El caché de obsidian.nvim está desactivado", vim.log.levels.WARN)
    return
  end

  cache.when_ready(vim.schedule_wrap(function()
    if not vim.api.nvim_buf_is_valid(bufnr) then
      return
    end

    local uv = vim.uv or vim.loop
    local cur_path = vim.fs.normalize(uv.fs_realpath(tostring(note.path)) or tostring(note.path))
    local cur_dir = vim.fs.dirname(cur_path)
    local cur_rel_obj = note.path:vault_relative_path()
    local cur_rel = vim.fs.normalize(tostring(cur_rel_obj or note.path.name))
    local cur_rel_no_ext = cur_rel:gsub("%.md$", "")
    local cur_rel_dir = vim.fs.dirname(cur_rel_no_ext)
    if cur_rel_dir == "." then
      cur_rel_dir = ""
    end
    local cur_stem = note.path.stem
    local cur_id = tostring(note.id)

    local rows = cache.notes.all()

    -- Tags de la nota actual (combinando buffer actual y caché)
    local cur_tags = {}
    for _, t in ipairs(note.tags or {}) do
      local norm = tostring(t):lower():gsub("^#", "")
      if norm ~= "" then
        cur_tags[norm] = true
      end
    end
    local cur_row = rows[cur_path] or rows[tostring(note.path)]
    if cur_row and cur_row.tags then
      for _, t in ipairs(cur_row.tags) do
        local norm = tostring(t):lower():gsub("^#", "")
        if norm ~= "" then
          cur_tags[norm] = true
        end
      end
    end

    -- Enlaces ya presentes en el buffer actual para no sugerir duplicados
    local buf_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    local existing_links = {}
    for _, line in ipairs(buf_lines) do
      for target in line:gmatch("%[%[([^%]|#]+)") do
        local norm = normalize_link_target(target, cur_rel_dir)
        if norm then
          existing_links[norm] = true
        end
      end
      for target in line:gmatch("%[[^%]]*%]%(([^)#]+)%)") do
        local norm = normalize_link_target(target, cur_rel_dir)
        if norm then
          existing_links[norm] = true
        end
      end
    end

    local dir = api.resolve_workspace_dir(cur_path)
    local workspace = api.find_workspace(dir)
    local templates_dir = api.templates_dir(workspace)
    local templates_str = templates_dir and vim.fs.normalize(tostring(templates_dir)) or nil

    -- Primera pasada: contar stems para detectar nombres repetidos (ej. _index)
    local stem_counts = {}
    for path in pairs(rows) do
      local norm_path = vim.fs.normalize(path)
      if not templates_str or not fs_util.is_subpath(norm_path, templates_str) then
        local stem = vim.fn.fnamemodify(norm_path, ":t:r")
        stem_counts[stem] = (stem_counts[stem] or 0) + 1
      end
    end

    -- Segunda pasada: puntuar notas candidatas
    local candidates = {}
    for path, row in pairs(rows) do
      local cand_path = vim.fs.normalize(uv.fs_realpath(path) or path)
      if cand_path ~= cur_path and (not templates_str or not fs_util.is_subpath(cand_path, templates_str)) then
        local ok, cand = pcall(Note.from_cache, path, row)
        if ok and cand and cand.path then
          local cand_rel_obj = cand.path:vault_relative_path()
          local cand_rel = vim.fs.normalize(tostring(cand_rel_obj or cand.path.name))
          local cand_rel_no_ext = cand_rel:gsub("%.md$", "")
          local cand_stem = cand.path.stem
          local unique_stem = (stem_counts[cand_stem] or 0) <= 1

          local already_linked = existing_links[cand_rel_no_ext:lower()]
            or existing_links[cand_rel:lower()]
            or (unique_stem and (existing_links[cand_stem:lower()] or existing_links[tostring(cand.id):lower()]))

          if not already_linked then
            local score = 0
            local reasons = {}

            -- 1. Tags compartidos (+3 cada uno)
            local shared_tags = {}
            local seen_tag = {}
            for _, t in ipairs(row.tags or cand.tags or {}) do
              local norm = tostring(t):lower():gsub("^#", "")
              if cur_tags[norm] and not seen_tag[norm] then
                seen_tag[norm] = true
                shared_tags[#shared_tags + 1] = norm
              end
            end
            if #shared_tags > 0 then
              score = score + (3 * #shared_tags)
              table.sort(shared_tags)
              reasons[#reasons + 1] = "tags: " .. table.concat(shared_tags, ", ")
            end

            -- 2. Cercanía en carpetas (+2 misma carpeta, +1 padre/hijo)
            local cand_dir = vim.fs.dirname(cand_path)
            if cand_dir == cur_dir then
              score = score + 2
              reasons[#reasons + 1] = "misma carpeta"
            elseif cand_dir == vim.fs.dirname(cur_dir) or vim.fs.dirname(cand_dir) == cur_dir then
              score = score + 1
              reasons[#reasons + 1] = "carpeta relacionada"
            end

            -- 3. Backlink entrante (+2 si la otra nota ya enlaza a la actual)
            local cand_rel_dir = vim.fs.dirname(cand_rel_no_ext)
            if cand_rel_dir == "." then
              cand_rel_dir = ""
            end
            local cur_unique_stem = (stem_counts[cur_stem] or 0) <= 1
            for _, lnk in ipairs(row.links_out or {}) do
              local t = normalize_link_target(lnk.target, cand_rel_dir)
              if
                t
                and (
                  t == cur_rel_no_ext:lower()
                  or t == cur_rel:lower()
                  or (cur_unique_stem and (t == cur_stem:lower() or t == cur_id:lower()))
                )
              then
                score = score + 2
                reasons[#reasons + 1] = "backlink"
                break
              end
            end

            if score > 0 then
              local link_text = unique_stem and cand:format_link() or cand:format_link({ format = "absolute" })
              candidates[#candidates + 1] = {
                path = cand_path,
                rel = cand_rel_no_ext,
                link = link_text,
                score = score,
                display = string.format("[★%d] %s (%s)", score, cand_rel_no_ext, table.concat(reasons, " · ")),
              }
            end
          end
        end
      end
    end

    if #candidates == 0 then
      vim.notify("No hay enlaces relacionados nuevos para sugerir", vim.log.levels.INFO)
      return
    end

    table.sort(candidates, function(a, b)
      if a.score ~= b.score then
        return a.score > b.score
      end
      return a.rel < b.rel
    end)

    picker.select(candidates, {
      prompt = "Enlaces relacionados (Tab: varios, Enter: insertar)",
      allow_multiple = true,
      format_item = function(c)
        return c.display
      end,
      preview_item = function(c)
        return picker.preview_path(c.path)
      end,
    }, function(choices)
      if not choices or #choices == 0 or not vim.api.nvim_buf_is_valid(bufnr) then
        return
      end

      local current_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      local existing_lines = {}
      for _, l in ipairs(current_lines) do
        existing_lines[vim.trim(l)] = true
      end

      local to_insert = {}
      local seen_choice = {}
      for _, c in ipairs(choices) do
        local bullet = "- " .. c.link
        if not existing_lines[bullet] and not seen_choice[bullet] then
          seen_choice[bullet] = true
          to_insert[#to_insert + 1] = bullet
        end
      end

      if #to_insert == 0 then
        return
      end

      local heading_idx
      for idx, l in ipairs(current_lines) do
        if l:match("^##%s+Enlaces relacionados%s*$") then
          heading_idx = idx
          break
        end
      end

      if heading_idx then
        local section_end = #current_lines
        for idx = heading_idx + 1, #current_lines do
          if current_lines[idx]:match("^##?%s+") then
            section_end = idx - 1
            break
          end
        end

        local insert_at = section_end
        while insert_at > heading_idx and current_lines[insert_at]:match("^%s*$") do
          insert_at = insert_at - 1
        end

        if insert_at == heading_idx then
          if heading_idx < #current_lines and current_lines[heading_idx + 1]:match("^%s*$") then
            vim.api.nvim_buf_set_lines(bufnr, heading_idx + 1, heading_idx + 1, false, to_insert)
          else
            local block = { "" }
            vim.list_extend(block, to_insert)
            vim.api.nvim_buf_set_lines(bufnr, heading_idx, heading_idx, false, block)
          end
        else
          vim.api.nvim_buf_set_lines(bufnr, insert_at, insert_at, false, to_insert)
        end
      else
        local last_nonempty = #current_lines
        while last_nonempty > 0 and current_lines[last_nonempty]:match("^%s*$") do
          last_nonempty = last_nonempty - 1
        end

        local block = last_nonempty > 0 and { "", "## Enlaces relacionados", "" }
          or { "## Enlaces relacionados", "" }
        vim.list_extend(block, to_insert)
        vim.api.nvim_buf_set_lines(bufnr, last_nonempty, #current_lines, false, block)
      end

      vim.notify("Insertados " .. #to_insert .. " enlace(s) relacionado(s)")
    end)
  end))
end

-- Exportar nota completa o selección visual a PDF (Carta o Teléfono vertical)
export_markdown_to_pdf = function(opts)
  opts = opts or {}
  local bufnr = vim.api.nvim_get_current_buf()
  local buf_path = vim.api.nvim_buf_get_name(bufnr)

  if vim.fn.executable("pandoc") == 0 or vim.fn.executable("weasyprint") == 0 then
    vim.notify("Falta 'pandoc' o 'weasyprint' en el PATH del sistema.", vim.log.levels.ERROR)
    return
  end

  local script_path = vim.fs.joinpath(vim.fn.stdpath("config"), "scripts", "md2pdf.py")
  if not (vim.uv or vim.loop).fs_stat(script_path) then
    vim.notify("No se encontró el script: " .. script_path, vim.log.levels.ERROR)
    return
  end

  local lines
  local is_selection = opts.selection == true
  if is_selection then
    if opts.line1 and opts.line2 then
      lines = vim.api.nvim_buf_get_lines(bufnr, opts.line1 - 1, opts.line2, false)
    else
      local mode = vim.fn.mode()
      lines = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
    end
  else
    lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  end

  local content = table.concat(lines, "\n")
  if vim.trim(content) == "" then
    vim.notify("No hay contenido para exportar a PDF.", vim.log.levels.WARN)
    return
  end

  local choices = {
    { label = "Carta (US Letter)", format = "letter" },
    { label = "Teléfono (vertical, sin scroll horizontal)", format = "mobile" },
  }

  vim.ui.select(choices, {
    prompt = is_selection and "Exportar selección a PDF:" or "Exportar nota completa a PDF:",
    format_item = function(item)
      return item.label
    end,
  }, function(choice)
    if not choice then
      return
    end

    local python_cmd
    if vim.fn.has("win32") == 1 then
      if vim.fn.executable("py") == 1 then
        python_cmd = { "py", "-3" }
      elseif vim.fn.executable("python") == 1 then
        python_cmd = { "python" }
      elseif vim.fn.executable("python3") == 1 then
        python_cmd = { "python3" }
      end
    else
      if vim.fn.executable("python3") == 1 then
        python_cmd = { "python3" }
      elseif vim.fn.executable("python") == 1 then
        python_cmd = { "python" }
      end
    end

    if not python_cmd then
      vim.notify("No se encontró Python (python3/python) en el PATH.", vim.log.levels.ERROR)
      return
    end

    local cmd = vim.list_extend(vim.deepcopy(python_cmd), {
      script_path,
      "--format",
      choice.format,
      "--vault-dir",
      wiki_dir,
    })
    if buf_path ~= "" then
      vim.list_extend(cmd, { "--source-path", buf_path })
    end
    if is_selection then
      table.insert(cmd, "--selection")
    end

    vim.notify("Generando PDF (" .. choice.label .. ")...", vim.log.levels.INFO)

    vim.system(cmd, { stdin = content, text = true }, function(res)
      vim.schedule(function()
        if res.code ~= 0 then
          local err = vim.trim(res.stderr or "")
          if err == "" then
            err = "código " .. tostring(res.code)
          end
          vim.notify("Error al exportar PDF: " .. err, vim.log.levels.ERROR)
          return
        end

        local out_path = vim.trim(res.stdout or "")
        vim.notify("PDF exportado: " .. out_path, vim.log.levels.INFO)
      end)
    end)
  end)
end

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
          flash = true,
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

    -- Autocierre inteligente de paréntesis, corchetes, llaves y comillas
    {
      "echasnovski/mini.pairs",
      version = false,
      event = "InsertEnter",
      opts = {
        modes = { insert = true, command = false, terminal = false },
        mappings = {
          -- Evita generar una 4.ª comilla invertida al escribir bloques ``` en Markdown
          ["`"] = { action = "closeopen", pair = "``", neigh_pattern = "[^\\`].", register = { cr = false } },
        },
      },
    },

    -- Envolver, borrar o reemplazar delimitadores (paréntesis, comillas, etc.)
    -- Usa prefijo `gz` para no chocar con `sd`/`sh` (paneles/buffers) ni `gs` (Flash)
    {
      "echasnovski/mini.surround",
      version = false,
      event = "VeryLazy",
      opts = {
        mappings = {
          add = "gza",
          delete = "gzd",
          find = "gzf",
          find_left = "gzF",
          highlight = "gzh",
          replace = "gzr",
          update_n_lines = "gzn",
        },
      },
    },

    -- Navegación rápida tipo EasyMotion (etiquetas de salto en pantalla)
    {
      "folke/flash.nvim",
      event = "VeryLazy",
      opts = {},
      keys = {
        { "gs", mode = { "n", "x", "o" }, function() require("flash").jump() end, desc = "Flash: Saltar" },
        { "<leader>s", mode = { "n", "x", "o" }, function() require("flash").jump() end, desc = "Saltar con Flash" },
        { "gS", mode = { "n", "x", "o" }, function() require("flash").treesitter() end, desc = "Flash: Seleccionar bloque (Treesitter)" },
        { "r", mode = "o", function() require("flash").remote() end, desc = "Flash: Acción remota" },
        { "R", mode = { "o", "x" }, function() require("flash").treesitter_search() end, desc = "Flash: Búsqueda Treesitter" },
        { "<c-s>", mode = { "c" }, function() require("flash").toggle() end, desc = "Flash: Alternar en búsqueda (/)" },
      },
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
          { "gz", group = "Surround (envolver)", mode = { "n", "x" } },
        },
      },
    },

    -- Resaltado y búsqueda global de tareas/etiquetas (funciona en texto Markdown, fuera de comentarios)
    {
      "folke/todo-comments.nvim",
      event = { "BufReadPost", "BufNewFile" },
      dependencies = { "nvim-lua/plenary.nvim", "folke/snacks.nvim" },
      opts = {
        signs = true,
        merge_keywords = false,
        keywords = {
          TODO = { icon = " ", color = "info", alt = { "PENDIENTE" } },
          NEXT = { icon = "󱐋 ", color = "next" },
          WAITING = { icon = " ", color = "warning", alt = { "WAIT", "ESPERANDO" } },
          INVESTIGAR = { icon = " ", color = "hint", alt = { "RESEARCH", "DUDA" } },
          REVISAR = { icon = " ", color = "default", alt = { "REVIEW", "FIX", "FIXME" } },
          DONE = { icon = "󰄬 ", color = "done", alt = { "HECHO" } },
          CANCELLED = { icon = "󰜺 ", color = "error", alt = { "CANCELADO" } },
          NOTE = { icon = " ", color = "hint", alt = { "NOTA", "INFO" } },
          WARN = { icon = " ", color = "warning", alt = { "WARNING" } },
        },
        highlight = {
          comments_only = false, -- Necesario para detectar etiquetas en texto normal de Markdown
          keyword = "wide",
          after = "fg",
        },
        colors = {
          error = { "#f38ba8" },
          warning = { "#f9e2af" },
          info = { "#89b4fa" },
          hint = { "#94e2d5" },
          default = { "#cba6f7" },
          next = { "#fab387" },
          done = { "#a6e3a1" },
        },
      },
      keys = {
        { "]t", function() require("todo-comments").jump_next() end, desc = "Siguiente TODO" },
        { "[t", function() require("todo-comments").jump_prev() end, desc = "Anterior TODO" },
        {
          "<leader>ft",
          function()
            Snacks.picker.todo_comments({
              cwd = wiki_dir,
              keywords = { "TODO", "PENDIENTE", "NEXT", "WAITING", "WAIT", "ESPERANDO", "INVESTIGAR", "RESEARCH", "DUDA", "REVISAR", "REVIEW", "FIX", "FIXME" },
            })
          end,
          desc = "Buscar pendientes (TODO/WAITING/etc.) en el Wiki",
        },
        {
          "<leader>fT",
          function()
            Snacks.picker.todo_comments({ cwd = wiki_dir })
          end,
          desc = "Buscar todas las etiquetas (incl. DONE/CANCELLED)",
        },
        {
          "<leader>fb",
          function()
            local file = vim.api.nvim_buf_get_name(0)
            if file == "" then
              vim.notify("El buffer actual aún no está guardado en disco", vim.log.levels.WARN)
              return
            end
            Snacks.picker.todo_comments({ dirs = { file } })
          end,
          desc = "Buscar TODOs en el archivo actual",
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

        -- Usa ruta relativa al vault en wikilinks para evitar colisiones (p. ej. _index.md)
        link = {
          style = "wiki",
          format = "absolute",
        },

        picker = {
          name = "snacks.picker",
        },

        completion = {
          min_chars = 2,
        },

        cache = {
          enabled = true,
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
        {
          "<leader>oL",
          function()
            require("obsidian.actions").link_suggestions()
          end,
          desc = "Sugerir enlaces salientes (menciones)",
        },
        {
          "<leader>oB",
          function()
            require("obsidian.actions").backlink_suggestions()
          end,
          desc = "Sugerir backlinks entrantes (menciones)",
        },
        {
          "<leader>oR",
          insert_related_links,
          desc = "Sugerir e insertar enlaces relacionados",
        },
      },
    },
  },
})
