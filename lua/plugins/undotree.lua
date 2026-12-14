-- built into Neovim since 0.12 (replaces jiaoshijie/undotree); open() closes it when already open
return {
  dir = vim.env.VIMRUNTIME .. "/pack/dist/opt/nvim.undotree",
  name = "nvim.undotree",
  keys = {
    { "<leader>u", function() require("undotree").open() end, desc = "Undo tree" },
  },
}
