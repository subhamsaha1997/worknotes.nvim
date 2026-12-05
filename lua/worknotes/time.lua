local config = require("worknotes.config")
local util = require("worknotes.util")
local ui = require("worknotes.ui")

local M = {}

local function command()
  return config.get().timew.command
end

function M.available()
  return util.executable(command())
end

function M.summary(range, callback)
  range = range and range ~= "" and range or ":day"
  util.run(command(), { "summary", range }, {}, function(result)
    if result.code ~= 0 then
      ui.error_from(result, "Timewarrior summary")
      callback(nil)
      return
    end
    callback(vim.split(result.stdout, "\n", { plain = true, trimempty = true }))
  end)
end

return M
