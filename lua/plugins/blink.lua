return {
  {
    "saghen/blink.cmp",
    version = "1.*",
    event = "InsertEnter",
    dependencies = {
      "L3MON4D3/LuaSnip",
    },
    ---@module 'blink.cmp'
    ---@type blink.cmp.Config
    opts = {
      keymap = {
        preset = "enter",
        ["<C-Space>"] = { "show", "show_documentation", "hide_documentation" },

        ["<C-j>"] = { "snippet_forward", "fallback" },
        ["<C-k>"] = { "snippet_backward", "fallback" },

        ["<C-u>"] = { "scroll_documentation_down", "fallback" },
        ["<C-d>"] = { "scroll_documentation_up", "fallback" },
      },
      appearance = {
        nerd_font_variant = "mono",
      },
      snippets = { preset = "luasnip" },
      sources = { default = { "lsp", "snippets", "path", "buffer" } },
      completion = {
        documentation = { auto_show = true, auto_show_delay_ms = 200 },
        ghost_text = { enabled = true },
        menu = {
          border = "rounded",
          draw = {
            columns = {
              { "kind_icon" },
              { "label", "label_description", gap = 1 },
              { "kind" },
            },
            -- icons and colours from mini.icons (lsp kinds; file icons for path
            -- completions): same set as the rest of the editor, colours follow the theme
            components = {
              kind_icon = {
                text = function(ctx)
                  return ctx.source_id == "path" and require("mini.icons").get("file", ctx.label) .. ctx.icon_gap
                    or require("mini.icons").get("lsp", ctx.kind) .. ctx.icon_gap
                end,
                highlight = function(ctx)
                  local _, hl = require("mini.icons").get(ctx.source_id == "path" and "file" or "lsp",
                    ctx.source_id == "path" and ctx.label or ctx.kind)
                  return hl
                end,
              },
              kind = {
                highlight = function(ctx)
                  local _, hl = require("mini.icons").get("lsp", ctx.kind)
                  return hl
                end,
              },
            },
          },
        },
      },
      signature = { enabled = true },
      fuzzy = { implementation = "prefer_rust_with_warning" },
    },
    opts_extend = { "sources.default" },
  },
}
