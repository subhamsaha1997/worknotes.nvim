local M = {}

local function lines(...)
  return { ... }
end

local function yaml_string(value)
  value = tostring(value or "")
  value = value:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", " ")
  return '"' .. value .. '"'
end

local defaults = {
  root = vim.fn.expand("~/notes"),
  extension = "md",
  dirs = {
    notes = "notes",
    meetings = "meetings",
    journal = "journal",
    tasks = "tasks",
  },
  task = {
    command = "task",
    default_project = nil,
  },
  timew = {
    command = "timew",
  },
  zk = {
    command = "zk",
    enabled = true,
  },
  ripgrep = {
    command = "rg",
  },
  keymaps = {
    enabled = false,
    prefix = "<leader>w",
    group_name = "Worknotes",
  },
  markdown_preview = {
    -- Open markdown-preview.nvim automatically when it is installed. Set this
    -- to false to keep the Markdown scratch buffer inside Neovim only.
    auto_open = true,
  },
  templates = {
    note = function(ctx)
      return lines(
        "---",
        "title: " .. yaml_string(ctx.title),
        "date: " .. ctx.date,
        "tags: []",
        "---",
        "",
        "# " .. ctx.title,
        ""
      )
    end,
    meeting = function(ctx)
      return lines(
        "---",
        "title: " .. yaml_string(ctx.title),
        "date: " .. ctx.date,
        "type: meeting",
        "tags: [meeting]",
        "---",
        "",
        "# " .. ctx.title,
        "",
        "## Participants",
        "",
        "## Discussion",
        "",
        "## Decisions",
        "",
        "## Actions",
        ""
      )
    end,
    journal = function(ctx)
      return lines(
        "---",
        "title: " .. yaml_string(ctx.date),
        "date: " .. ctx.date,
        "type: journal",
        "tags: [journal]",
        "---",
        "",
        "# " .. ctx.date,
        "",
        "## Focus",
        "",
        "## Log",
        "",
        "## Notes",
        "",
        "## Actions",
        ""
      )
    end,
    task = function(ctx)
      local content = lines(
        "---",
        "title: " .. yaml_string(ctx.title),
        "task_uuid: " .. ctx.uuid,
        "task_status: " .. (ctx.status or "pending"),
        "project: " .. yaml_string(ctx.project),
        "date: " .. ctx.date,
        "tags: [task]",
        "---",
        "",
        "# " .. ctx.title,
        "",
        "Taskwarrior UUID: `" .. ctx.uuid .. "`"
      )
      if ctx.source then
        vim.list_extend(content, { "", "## Source", "", ctx.source })
      end
      vim.list_extend(content, {
        "",
        "## Context",
        "",
        "## Working log",
        "",
        "## References",
        ""
      })
      return content
    end,
    review = function(ctx)
      return lines(
        "---",
        "title: " .. yaml_string(ctx.title),
        "date: " .. ctx.date,
        "type: review",
        "period: " .. ctx.period,
        "tags: [review]",
        "---",
        "",
        "# " .. ctx.title,
        "",
        "## Completed tasks",
        "",
        "## Pending tasks",
        "",
        "## Time summary",
        "",
        "## Reflection",
        ""
      )
    end,
  },
}

M.options = vim.deepcopy(defaults)

function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
  M.options.root = vim.fn.fnamemodify(vim.fn.expand(M.options.root), ":p"):gsub("/$", "")
  return M.options
end

function M.get()
  return M.options
end

return M
