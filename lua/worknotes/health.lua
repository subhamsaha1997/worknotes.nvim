local config = require("worknotes.config")
local util = require("worknotes.util")

local M = {}

function M.check()
  vim.health.start("worknotes.nvim")
  local opts = config.get()
  if vim.fn.isdirectory(opts.root) == 1 then
    vim.health.ok("Notebook root exists: " .. opts.root)
  else
    vim.health.warn("Notebook root will be created on the first note: " .. opts.root)
  end

  local checks = {
    { "Taskwarrior", opts.task.command, "Required for task features" },
    { "Timewarrior", opts.timew.command, "Optional; required for :WorkTimer and reviews" },
    { "zk", opts.zk.command, "Optional; rg fallback is used for :WorkSearch" },
    { "ripgrep", opts.ripgrep.command, "Optional fallback for :WorkSearch" },
  }
  for _, check in ipairs(checks) do
    if util.executable(check[2]) then
      vim.health.ok(check[1] .. " executable found: " .. check[2])
    else
      vim.health.warn(check[1] .. " executable not found: " .. check[2], { check[3] })
    end
  end

  if vim.fn.has("nvim-0.10") == 1 then
    vim.health.ok("Neovim supports vim.system")
  else
    vim.health.error("Neovim 0.10+ is required")
  end
end

return M
