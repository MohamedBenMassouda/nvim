return {
  { "artemave/workspace-diagnostics.nvim", lazy = true },
  {
    "mason-org/mason.nvim",
    cmd = { "Mason", "MasonInstall", "MasonUpdate", "MasonUninstall" },
    opts = {},
  },
  {
    "neovim/nvim-lspconfig",
    dependencies = {
      "mason-org/mason-lspconfig.nvim",
      "b0o/SchemaStore.nvim",
    },
    config = function()
      -- Diagnostics keymaps (global; not LSP-exclusive)
      vim.keymap.set("n", "gl", vim.diagnostic.open_float)
      vim.keymap.set("n", "[d", function()
        vim.diagnostic.jump({ count = -1 })
      end)
      vim.keymap.set("n", "]d", function()
        vim.diagnostic.jump({ count = 1 })
      end)

      vim.api.nvim_create_autocmd("LspAttach", {
        desc = "LSP actions",
        callback = function(event)
          local opts = { buffer = event.buf }
          vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)
          vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)
          vim.keymap.set("n", "gD", vim.lsp.buf.declaration, opts)
          vim.keymap.set("n", "gi", "<CMD>FzfLua lsp_implementations<CR>", opts)
          vim.keymap.set("n", "go", vim.lsp.buf.type_definition, opts)
          vim.keymap.set("n", "gr", "<CMD>FzfLua lsp_references<CR>", opts)
          vim.keymap.set("n", "<leader>fS", "<CMD>FzfLua lsp_live_workspace_symbols<CR>", {
            buffer = event.buf,
            desc = "Workspace Symbols",
          })
          vim.keymap.set("n", "<leader>fo", "<CMD>FzfLua lsp_document_symbols<CR>", {
            buffer = event.buf,
            desc = "Document Symbols",
          })

          local client = vim.lsp.get_client_by_id(event.data.client_id)
          if client and client:supports_method("textDocument/inlayHint", event.buf) then
            vim.lsp.inlay_hint.enable(true, { bufnr = event.buf })
          end
          if client and client:supports_method("textDocument/foldingRange", event.buf) then
            local win = vim.fn.bufwinid(event.buf)
            if win ~= -1 then
              vim.wo[win][0].foldexpr = "v:lua.vim.lsp.foldexpr()"
            end
          end
          vim.keymap.set("n", "gs", vim.lsp.buf.signature_help, opts)
          vim.keymap.set("n", "<F2>", vim.lsp.buf.rename, opts)
          -- vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, opts)
          vim.keymap.set("n", "<F2>", function()
            return ":IncRename " .. vim.fn.expand("<cword>")
          end, vim.tbl_extend("force", opts, { expr = true }))
          vim.keymap.set("n", "<leader>rn", function()
            return ":IncRename " .. vim.fn.expand("<cword>")
          end, vim.tbl_extend("force", opts, { expr = true }))
          vim.keymap.set({ "n", "x" }, "<F3>", function()
            vim.lsp.buf.format({ async = true })
          end, opts)
          vim.keymap.set("n", "<F4>", vim.lsp.buf.code_action, opts)
          vim.keymap.set({ "n", "x" }, "<leader>ca", vim.lsp.buf.code_action, opts)
        end,
      })

      -- Pull diagnostics for the whole project, not just open buffers. This used
      -- to run from on_attach, which meant every first file open pushed every
      -- file in the solution/repo to the server before you could type. Cheap on
      -- Linux, seconds on macOS, so macOS gets it on demand instead.
      local function workspace_diagnostics(client, bufnr)
        if client:supports_method("workspace/diagnostic", bufnr) then
          vim.lsp.buf.workspace_diagnostics({ client_id = client.id })
        else
          require("workspace-diagnostics").populate_workspace_diagnostics(client, bufnr)
        end
      end

      vim.keymap.set("n", "<leader>xw", function()
        for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
          workspace_diagnostics(client, 0)
        end
      end, { desc = "Load workspace diagnostics" })

      -- Cap inlay hint length. Long inferred types (TS object types especially)
      -- otherwise push the rest of the line off screen. Full type stays on K.
      local max_hint = 30
      local function clip(text, budget)
        if vim.fn.strchars(text) <= budget then
          return text, budget - vim.fn.strchars(text)
        end
        return vim.fn.strcharpart(text, 0, budget) .. "…", 0
      end
      local inlay_hint_handler = vim.lsp.handlers["textDocument/inlayHint"]
      vim.lsp.handlers["textDocument/inlayHint"] = function(err, result, ctx, config)
        for _, hint in ipairs(result or {}) do
          if type(hint.label) == "string" then
            hint.label = clip(hint.label, max_hint)
          else -- InlayHintLabelPart[]
            local parts, budget = {}, max_hint
            for _, part in ipairs(hint.label) do
              if budget == 0 then
                break
              end
              part.value, budget = clip(part.value, budget)
              parts[#parts + 1] = part
            end
            hint.label = parts
          end
        end
        return inlay_hint_handler(err, result, ctx, config)
      end

      -- Apply cmp capabilities to every server, including roslyn
      vim.lsp.config("*", {
        capabilities = require("blink.cmp").get_lsp_capabilities(),
        on_attach = not vim.g.is_mac and workspace_diagnostics or nil,
      })

      -- Python: ty (Astral, Rust) for types/completion/hover, ruff for lint + format.
      -- Measured on a Django project: first completion 73 ms vs basedpyright's 1.3 s,
      -- 150 MB vs 445 MB. ty needs the project's .venv (or $VIRTUAL_ENV) to see packages.
      vim.lsp.config("ruff", {
        on_attach = function(client, bufnr)
          client.server_capabilities.hoverProvider = false -- ty's hover has the types
          if not vim.g.is_mac then
            workspace_diagnostics(client, bufnr)
          end
        end,
      })

      -- C/C++: clangd from the system (pacman clang). For make projects, `bear -- make`
      -- writes the compile_commands.json it needs. Indexing capped at 4 low-priority
      -- threads so a big project doesn't take over the CPU, and no workspace_diagnostics:
      -- clangd can't pull them, the fallback would open every C file in the repo.
      vim.lsp.config("clangd", {
        cmd = { "clangd", "-j=4", "--background-index-priority=low" },
        on_attach = function() end,
      })
      vim.lsp.enable("clangd")

      -- SchemaStore: completion/validation for wrangler.jsonc, tsconfig,
      -- package.json, GitHub Actions, docker-compose, ...
      vim.lsp.config("jsonls", {
        settings = {
          json = { schemas = require("schemastore").json.schemas(), validate = { enable = true } },
        },
      })
      vim.lsp.config("yamlls", {
        settings = {
          yaml = {
            schemaStore = { enable = false, url = "" }, -- use SchemaStore.nvim's copy
            schemas = require("schemastore").yaml.schemas(),
          },
        },
      })

      require("mason").setup({
        registries = {
          "github:mason-org/mason-registry",
          "github:Crashdummyy/mason-registry", -- provides the roslyn server
        },
      })

      require("mason-lspconfig").setup({
        ensure_installed = {
          "lua_ls",
          "tsc",
          "ty",
          "ruff",
          -- eslint/biome only attach in projects that have their config file
          "eslint",
          "biome",
          "jsonls",
          "yamlls",
          "golangci_lint_ls",
        },
        -- automatic_enable is on by default: installed servers get vim.lsp.enable'd
      })
    end,
  },
}
