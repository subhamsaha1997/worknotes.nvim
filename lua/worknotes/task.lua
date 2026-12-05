local config = require("worknotes.config")
local util = require("worknotes.util")
local ui = require("worknotes.ui")

local M = {}

local function command()
  return config.get().task.command
end

local function task_args(filter)
  local args = {}
  vim.list_extend(args, util.split_words(filter))
  return args
end

function M.available()
  return util.executable(command())
end

function M.export(filter, callback)
  local args = task_args(filter)
  table.insert(args, "export")
  util.run(command(), args, {}, function(result)
    if result.code ~= 0 then
      ui.error_from(result, "Taskwarrior export")
      callback(nil)
      return
    end
    local decoded, error_message = util.decode_json(result.stdout)
    if not decoded then
      util.notify("Could not parse Taskwarrior JSON: " .. tostring(error_message), vim.log.levels.ERROR)
      callback(nil)
      return
    end
    callback(decoded)
  end)
end

function M.export_one(id, callback)
  if not id or id == "" then
    callback(nil)
    return
  end
  M.export(id, function(tasks)
    if not tasks or #tasks == 0 then
      util.notify("Task not found: " .. id, vim.log.levels.WARN)
      callback(nil)
      return
    end
    callback(tasks[1])
  end)
end

function M.add(description, callback)
  local args = { "rc.verbose=new-uuid", "add" }
  local project = config.get().task.default_project
  if project and project ~= "" then
    table.insert(args, "project:" .. project)
  end
  table.insert(args, "--")
  table.insert(args, description)
  util.run(command(), args, {}, function(result)
    if result.code ~= 0 then
      ui.error_from(result, "Creating Taskwarrior task")
      callback(nil)
      return
    end
    local uuid = util.find_uuid(result.stdout)
    if not uuid then
      util.notify("Taskwarrior created a task but did not return a UUID", vim.log.levels.ERROR)
      callback(nil)
      return
    end
    M.export_one(uuid, callback)
  end)
end

function M.run(id, action, callback)
  local args = {}
  if id and id ~= "" then
    table.insert(args, id)
  end
  vim.list_extend(args, util.split_words(action))
  util.run(command(), args, {}, function(result)
    if result.code ~= 0 then
      ui.error_from(result, "Taskwarrior " .. action)
      callback(false, result)
      return
    end
    callback(true, result)
  end)
end

function M.annotate(id, text, callback)
  util.run(command(), { id, "annotate", text }, {}, function(result)
    if result.code ~= 0 then
      ui.error_from(result, "Annotating Taskwarrior task")
      callback(false, result)
      return
    end
    callback(true, result)
  end)
end

function M.format(task)
  local bits = { task.description or "(untitled task)" }
  if task.project and task.project ~= "" then
    table.insert(bits, "[" .. task.project .. "]")
  end
  if task.due then
    table.insert(bits, "due " .. task.due:sub(1, 10))
  end
  return table.concat(bits, "  ")
end

function M.to_markdown(tasks)
  local lines = {}
  for _, task in ipairs(tasks or {}) do
    local checked = task.status == "completed" and "x" or " "
    local suffix = ""
    if task.project and task.project ~= "" then
      suffix = " _(project: " .. task.project .. ")_"
    end
    table.insert(lines, string.format("- [%s] %s%s <!-- worknotes:task %s -->", checked, task.description or "", suffix, task.uuid))
  end
  return lines
end

function M.active(callback)
  M.export("+ACTIVE", function(tasks)
    callback(tasks and tasks[1] or nil)
  end)
end

return M
