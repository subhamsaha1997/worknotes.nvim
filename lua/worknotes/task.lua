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
  M.run_args(args, callback, "Taskwarrior " .. action)
end

function M.delete(id, callback)
  -- Worknotes confirms the exact task in Neovim before this call. Taskwarrior
  -- normally asks for a second confirmation on stdin, which is unavailable to
  -- an asynchronous vim.system() invocation. This is a per-command override;
  -- it does not change the user's Taskwarrior configuration.
  M.run_args({ "rc.confirmation=off", id, "delete" }, callback, "Taskwarrior delete")
end

function M.run_args(args, callback, label)
  util.run(command(), args, {}, function(result)
    if result.code ~= 0 then
      ui.error_from(result, label or "Taskwarrior command")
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

function M.export_sync(filter)
  local args = task_args(filter)
  table.insert(args, "export")
  local result = util.run_sync(command(), args, {})
  if result.code ~= 0 then
    return nil, util.trim(result.stderr) ~= "" and util.trim(result.stderr) or util.trim(result.stdout)
  end
  local decoded, error_message = util.decode_json(result.stdout)
  if not decoded then
    return nil, tostring(error_message)
  end
  return decoded
end

local function normalize_tags(value)
  local tags = {}
  local seen = {}
  for tag in (value or ""):gmatch("[^,%s]+") do
    tag = tag:gsub("^[+%-]", "")
    if tag ~= "" and not seen[tag] then
      table.insert(tags, tag)
      seen[tag] = true
    end
  end
  table.sort(tags)
  return tags
end

function M.tags_as_string(tags)
  local result = vim.deepcopy(tags or {})
  table.sort(result)
  return table.concat(result, ", ")
end

function M.update(id, current, desired, callback)
  if util.trim(desired.description or "") == "" then
    util.notify("Task description cannot be blank", vim.log.levels.ERROR)
    callback(false)
    return
  end

  local operations = {}
  local function modify(attribute, before, after)
    before = before or ""
    after = after or ""
    if before ~= after then
      table.insert(operations, { id, "modify", attribute .. ":" .. after })
    end
  end

  modify("description", current.description, desired.description)
  modify("project", current.project, desired.project)
  modify("due", current.due, desired.due)
  modify("priority", current.priority, desired.priority)

  local existing = {}
  for _, tag in ipairs(current.tags or {}) do
    existing[tag] = true
  end
  local requested = {}
  for _, tag in ipairs(normalize_tags(desired.tags)) do
    requested[tag] = true
  end
  local tag_modifiers = {}
  for tag in pairs(existing) do
    if not requested[tag] then
      table.insert(tag_modifiers, "-" .. tag)
    end
  end
  for tag in pairs(requested) do
    if not existing[tag] then
      table.insert(tag_modifiers, "+" .. tag)
    end
  end
  table.sort(tag_modifiers)
  if #tag_modifiers > 0 then
    local operation = { id, "modify" }
    vim.list_extend(operation, tag_modifiers)
    table.insert(operations, operation)
  end

  local function apply(index)
    local operation = operations[index]
    if not operation then
      callback(true)
      return
    end
    M.run_args(operation, function(ok)
      if ok then
        apply(index + 1)
      else
        callback(false)
      end
    end, "Updating Taskwarrior task")
  end
  apply(1)
end

return M
