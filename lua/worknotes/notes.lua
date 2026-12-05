local config = require("worknotes.config")
local ui = require("worknotes.ui")
local util = require("worknotes.util")

local M = {}

local function options()
  return config.get()
end

local function render(template_name, context)
  local template = options().templates[template_name]
  if type(template) ~= "function" then
    error("worknotes template '" .. template_name .. "' must be a function")
  end
  local content = template(context)
  if type(content) == "string" then
    return vim.split(content, "\n", { plain = true })
  end
  return content
end

local function strip_invalid_local_notebook_dir(path)
  if not vim.uv.fs_stat(path) then
    return false
  end

  local input = vim.fn.readfile(path)
  local output = {}
  local changed = false
  local index = 1

  while index <= #input do
    if input[index]:match("^%s*%[notebook%]%s*$") then
      local finish = index + 1
      local has_dir = false
      local only_dir_and_comments = true
      while finish <= #input and not input[finish]:match("^%s*%[[^%]]+%]%s*$") do
        local line = util.trim((input[finish]:gsub("%s*#.*$", "")))
        if line ~= "" then
          if line:match("^dir%s*=") then
            has_dir = true
          else
            only_dir_and_comments = false
          end
        end
        finish = finish + 1
      end

      if has_dir and only_dir_and_comments then
        changed = true
      else
        for section_index = index, finish - 1 do
          table.insert(output, input[section_index])
        end
      end
      index = finish
    else
      table.insert(output, input[index])
      index = index + 1
    end
  end

  if changed then
    vim.fn.writefile(output, path)
  end
  return changed
end

function M.root()
  return options().root
end

function M.dir(kind)
  local directory = options().dirs[kind]
  assert(directory, "unknown worknotes directory: " .. tostring(kind))
  return util.joinpath(M.root(), directory)
end

function M.path_for(kind, filename)
  return util.joinpath(M.dir(kind), filename)
end

function M.zk_config_path()
  return util.joinpath(M.root(), ".zk", "config.toml")
end

function M.zk_ready()
  return vim.uv.fs_stat(M.zk_config_path()) ~= nil
end

function M.bootstrap()
  util.ensure_dir(M.root())
  for _, directory in pairs(options().dirs) do
    util.ensure_dir(util.joinpath(M.root(), directory))
  end

  local config_path = M.zk_config_path()
  local created_zk_config = false
  if not vim.uv.fs_stat(config_path) then
    util.write_if_missing(config_path, {
      "[note]",
      'extension = "' .. options().extension .. '"',
      "",
      "[format.markdown]",
      'link-format = "wiki"',
      "hashtags = true",
      "",
    })
    created_zk_config = true
  end
  return created_zk_config, strip_invalid_local_notebook_dir(config_path)
end

function M.open_or_create(path, template_name, context)
  M.bootstrap()
  util.write_if_missing(path, render(template_name, context))
  util.open(path)
  return path
end

function M.create_note(title)
  local date = util.today()
  local filename = string.format("%s--%s.%s", date, util.slug(title), options().extension)
  local path = util.unique_path(M.path_for("notes", filename))
  return M.open_or_create(path, "note", { title = title, date = date })
end

function M.create_meeting(title)
  local date = util.today()
  local filename = string.format("%s--%s.%s", date, util.slug(title), options().extension)
  local path = util.unique_path(M.path_for("meetings", filename))
  return M.open_or_create(path, "meeting", { title = title, date = date })
end

function M.create_journal(date)
  if not date:match("^%d%d%d%d%-%d%d%-%d%d$") then
    util.notify("Journal dates must use YYYY-MM-DD", vim.log.levels.ERROR)
    return nil
  end
  local year = date:sub(1, 4)
  local filename = date .. "." .. options().extension
  local path = util.joinpath(M.dir("journal"), year, filename)
  return M.open_or_create(path, "journal", { title = date, date = date })
end

function M.create_task_note(task, source)
  local uuid = assert(task.uuid, "task must have a UUID")
  local path = M.path_for("tasks", uuid .. "." .. options().extension)
  local context = {
    title = task.description or uuid,
    uuid = uuid,
    status = task.status,
    project = task.project,
    date = util.today(),
    source = source,
  }
  return M.open_or_create(path, "task", context)
end

function M.open_review(period, completed_lines, pending_lines, time_lines)
  local date = util.today()
  local title = string.format("%s review — %s", period:gsub("^%l", string.upper), date)
  local content = render("review", { title = title, period = period, date = date })

  local function insert_after(heading, additions)
    if #additions == 0 then
      return
    end
    for index, line in ipairs(content) do
      if line == heading then
        local offset = 1
        for _, addition in ipairs(additions) do
          table.insert(content, index + offset, addition)
          offset = offset + 1
        end
        return
      end
    end
  end

  insert_after("## Completed tasks", completed_lines or {})
  insert_after("## Pending tasks", pending_lines or {})
  insert_after("## Time summary", time_lines or {})
  return ui.open_float(title, content, "markdown")
end

-- Kept as an alias for callers that used the original public helper. Reviews
-- are now always rendered in an ephemeral scratch buffer, never written to disk.
M.create_review = M.open_review

function M.find_task_marker(line)
  local uuid = line:match("<!%-%- worknotes:task ([^%s]+) %-%->")
  if uuid and util.is_uuid(uuid) then
    return uuid
  end
  uuid = line:match("<!%-%- tw:([^%s]+)")
  if uuid and util.is_uuid(uuid) then
    return uuid
  end
  return nil
end

function M.task_marker(uuid)
  return "<!-- worknotes:task " .. uuid .. " -->"
end

function M.parse_task_source(source)
  source = util.trim(source)
  if source == "" then
    return nil, nil
  end
  local path, line_number = source:match("^(.*):(%d+)$")
  if path and path ~= "" then
    return path, tonumber(line_number)
  end
  return source, nil
end

function M.line_description(line)
  local value = line:gsub("<!%-%-.-%-%->", "")
  value = value:gsub("^%s*[-*+]%s*%[[ xX]%]%s*", "")
  value = value:gsub("^%s*[-*+]%s*", "")
  return util.trim(value)
end

function M.with_task_marker(line, uuid)
  if M.find_task_marker(line) then
    return line
  end
  return util.trim(line) .. " " .. M.task_marker(uuid)
end

function M.with_checkbox(line, complete)
  local marker = complete and "[x]" or "[ ]"
  if line:find("%[[ xX]%]") then
    return line:gsub("%[[ xX]%]", marker, 1)
  end
  local prefix, text = line:match("^(%s*[-*+]%s*)(.*)$")
  if prefix then
    return prefix .. marker .. " " .. text
  end
  return "- " .. marker .. " " .. util.trim(line)
end

function M.current_task()
  local line = vim.api.nvim_get_current_line()
  return M.find_task_marker(line)
end

function M.replace_line(buffer, line_number, line)
  if vim.api.nvim_buf_is_valid(buffer) and vim.api.nvim_buf_is_loaded(buffer) then
    vim.api.nvim_buf_set_lines(buffer, line_number - 1, line_number, false, { line })
  end
end

return M
