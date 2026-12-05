local task = require("worknotes.task")
local ui = require("worknotes.ui")
local util = require("worknotes.util")

local M = {}

local function field(value)
  return value or ""
end

local function parse(lines)
  local values = {}
  for _, line in ipairs(lines) do
    local key, value = line:match("^(%a[%w_]*):%s*(.*)$")
    if key then
      values[key] = value
    end
  end
  return values
end

function M.open(task_item)
  local buffer = vim.api.nvim_create_buf(false, true)
  local width = math.min(math.max(64, vim.o.columns - 12), 100)
  local height = math.min(16, math.max(12, vim.o.lines - 8))
  local lines = {
    "# Worknotes task editor",
    "# Edit fields and write this buffer to apply changes through Taskwarrior.",
    "# Blank project, due, or priority clears that field. Tags are comma-separated.",
    "uuid: " .. task_item.uuid,
    "description: " .. field(task_item.description),
    "project: " .. field(task_item.project),
    "due: " .. field(task_item.due),
    "priority: " .. field(task_item.priority),
    "tags: " .. task.tags_as_string(task_item.tags),
  }
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
  vim.bo[buffer].buftype = "acwrite"
  vim.bo[buffer].bufhidden = "wipe"
  vim.bo[buffer].filetype = "worknotes-task"
  vim.bo[buffer].modifiable = true
  vim.api.nvim_open_win(buffer, true, {
    relative = "editor",
    width = width,
    height = height,
    col = math.floor((vim.o.columns - width) / 2),
    row = math.floor((vim.o.lines - height) / 2),
    style = "minimal",
    border = "rounded",
    title = " Edit Task ",
    title_pos = "center",
  })

  vim.api.nvim_create_autocmd("BufWriteCmd", {
    buffer = buffer,
    callback = function()
      local values = parse(vim.api.nvim_buf_get_lines(buffer, 0, -1, false))
      if values.uuid ~= task_item.uuid then
        util.notify("The task UUID is immutable", vim.log.levels.ERROR)
        return
      end
      task.update(task_item.uuid, task_item, {
        description = values.description or "",
        project = values.project or "",
        due = values.due or "",
        priority = values.priority or "",
        tags = values.tags or "",
      }, function(ok)
        if ok then
          vim.bo[buffer].modified = false
          ui.open_float("Task updated", { task_item.description or "Task", "", "Changes were saved to Taskwarrior." })
        end
      end)
    end,
  })
  vim.keymap.set("n", "<C-s>", "<cmd>write<cr>", { buffer = buffer, silent = true, desc = "Save Taskwarrior task" })
  vim.keymap.set("n", "q", "<cmd>bd!<cr>", { buffer = buffer, silent = true, desc = "Close task editor" })
end

return M
