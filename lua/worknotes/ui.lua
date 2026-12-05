local util = require("worknotes.util")

local M = {}

function M.open_float(title, content, filetype)
  local buffer_filetype = filetype or "markdown"
  local lines = type(content) == "table" and content or vim.split(content or "", "\n", { plain = true })
  if #lines == 0 then
    lines = { "" }
  end

  local max_width = math.max(20, vim.o.columns - 8)
  local width = math.min(max_width, 110)
  local height = math.min(math.max(8, #lines + 2), math.max(8, vim.o.lines - 6))
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.bo[buffer].buftype = "nofile"
  vim.bo[buffer].bufhidden = "wipe"
  vim.bo[buffer].swapfile = false
  vim.bo[buffer].undofile = false
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
  vim.api.nvim_open_win(buffer, true, {
    relative = "editor",
    width = width,
    height = height,
    col = math.floor((vim.o.columns - width) / 2),
    row = math.floor((vim.o.lines - height) / 2),
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
  })
  -- Set the filetype only after the floating window exists. Markdown renderers
  -- which attach on FileType/BufWinEnter can then see a visible buffer.
  vim.bo[buffer].filetype = buffer_filetype
  vim.bo[buffer].modifiable = false
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buffer, silent = true, desc = "Close worknotes window" })

  -- A renderer loaded lazily by the initial FileType event can miss that event.
  -- Replaying it on the next tick lets it attach without depending on a specific
  -- Markdown-rendering plugin.
  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(buffer) and vim.bo[buffer].filetype == buffer_filetype then
      vim.api.nvim_buf_call(buffer, function()
        vim.api.nvim_exec_autocmds("FileType", { pattern = buffer_filetype, modeline = false })
      end)
      vim.keymap.set("n", "q", "<cmd>close<cr>", {
        buffer = buffer,
        silent = true,
        desc = "Close worknotes window",
      })
    end
  end)
  return buffer
end

function M.select(items, prompt, format_item, callback)
  if #items == 0 then
    util.notify("No matches found", vim.log.levels.INFO)
    return
  end
  vim.ui.select(items, {
    prompt = prompt,
    format_item = format_item or tostring,
  }, callback)
end

function M.error_from(result, action)
  local message = util.trim(result.stderr)
  if message == "" then
    message = util.trim(result.stdout)
  end
  if message == "" then
    message = "exit code " .. tostring(result.code)
  end
  util.notify((action or "Command") .. " failed: " .. message, vim.log.levels.ERROR)
end

return M
