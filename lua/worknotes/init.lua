local config = require("worknotes.config")
local notes = require("worknotes.notes")
local task = require("worknotes.task")
local time = require("worknotes.time")
local ui = require("worknotes.ui")
local util = require("worknotes.util")
local editor = require("worknotes.editor")

local M = {}

local function with_task_id(callback)
  local id = notes.current_task()
  if id then
    callback(id)
    return
  end
  util.with_input("Task ID or UUID: ", "", callback)
end

local function task_source(task_item)
  for _, annotation in ipairs(task_item.annotations or {}) do
    local description = annotation.description or ""
    local source = description:match("^worknotes:%s*(.+)$")
    if source then
      return source
    end
  end
  return nil
end

local function source_path(source)
  local path, line_number = notes.parse_task_source(source)
  if not path or path == "[unnamed buffer]" then
    return nil, nil
  end
  if not path:match("^/") then
    path = util.joinpath(notes.root(), path)
  end
  return path, line_number
end

local function marker_line(buffer, uuid, preferred_line)
  local line_count = vim.api.nvim_buf_line_count(buffer)
  if preferred_line and preferred_line >= 1 and preferred_line <= line_count then
    local line = vim.api.nvim_buf_get_lines(buffer, preferred_line - 1, preferred_line, false)[1]
    if notes.find_task_marker(line or "") == uuid then
      return preferred_line
    end
  end
  for line_number, line in ipairs(vim.api.nvim_buf_get_lines(buffer, 0, -1, false)) do
    if notes.find_task_marker(line) == uuid then
      return line_number
    end
  end
  return nil
end

local function open_task_source(task_item)
  local source = task_source(task_item)
  if not source then
    return false
  end
  local path, preferred_line = source_path(source)
  if not path then
    util.notify("This task has no usable Worknotes source", vim.log.levels.WARN)
    return false
  end
  if not vim.uv.fs_stat(path) then
    util.notify("Task source file no longer exists: " .. path, vim.log.levels.WARN)
    return false
  end

  util.open(path)
  local line_number = marker_line(vim.api.nvim_get_current_buf(), task_item.uuid, preferred_line)
  if line_number then
    vim.api.nvim_win_set_cursor(0, { line_number, 0 })
  else
    util.notify("Opened task source, but its UUID marker was not found", vim.log.levels.WARN)
  end
  return true
end

function M.clues()
  local keymaps = config.get().keymaps
  local description = "+" .. (keymaps.group_name or "Worknotes")
  return {
    { mode = "n", keys = keymaps.prefix, desc = description },
    { mode = "x", keys = keymaps.prefix, desc = description },
  }
end

local function is_same_clue(existing, clue)
  if type(existing) ~= "table" or existing.keys ~= clue.keys or existing.desc ~= clue.desc then
    return false
  end
  if existing.mode == clue.mode then
    return true
  end
  if type(existing.mode) == "table" then
    for _, mode in ipairs(existing.mode) do
      if mode == clue.mode then
        return true
      end
    end
  end
  return false
end

function M.add_clues(clues)
  if type(clues) ~= "table" then
    error("worknotes.add_clues() expects a MiniClue clues table")
  end
  for _, clue in ipairs(M.clues()) do
    local present = false
    for _, existing in ipairs(clues) do
      if is_same_clue(existing, clue) then
        present = true
        break
      end
    end
    if not present then
      table.insert(clues, clue)
    end
  end
  return clues
end

local function set_default_keymaps()
  local keymaps = config.get().keymaps
  if not keymaps.enabled then
    return
  end
  local prefix = keymaps.prefix
  local maps = {
    { "n", prefix .. "m", "<cmd>WorkMeeting<cr>", "New meeting note" },
    { "n", prefix .. "j", "<cmd>WorkJournal<cr>", "Open daily journal" },
    { "n", prefix .. "n", "<cmd>WorkNote<cr>", "New note" },
    { "n", prefix .. "a", "<cmd>WorkTaskFromLine<cr>", "Task from line" },
    { "x", prefix .. "a", ":WorkTaskFromLine<cr>", "Tasks from selected lines" },
    { "n", prefix .. "t", "<cmd>WorkTaskToggle<cr>", "Toggle linked task" },
    { "n", prefix .. "e", "<cmd>WorkTaskEdit<cr>", "Edit linked task" },
    { "n", prefix .. "d", "<cmd>WorkTaskDelete<cr>", "Delete linked task" },
    { "n", prefix .. "o", "<cmd>WorkTaskSource<cr>", "Open task source" },
    { "n", prefix .. "w", "<cmd>WorkTasks<cr>", "Browse open tasks" },
    { "n", prefix .. "l", "<cmd>WorkLinkedTasks<cr>", "Browse linked tasks" },
    { "n", prefix .. "s", "<cmd>WorkTaskStart<cr>", "Start linked task" },
    { "n", prefix .. "S", "<cmd>WorkTaskStop<cr>", "Stop linked task" },
    { "n", prefix .. "f", "<cmd>WorkSearch<cr>", "Search notes" },
    { "n", prefix .. "p", "<cmd>WorkPick notes<cr>", "Pick a note" },
    { "n", prefix .. "T", "<cmd>WorkTelescope tasks<cr>", "Search tasks with Telescope" },
    { "n", prefix .. "q", "<cmd>WorkQuery<cr>", "Refresh task queries" },
    { "n", prefix .. "r", "<cmd>WorkReview week<cr>", "Weekly review" },
  }
  for _, map in ipairs(maps) do
    vim.keymap.set(map[1], map[2], map[3], { desc = map[4], silent = true })
  end
end

function M.setup(opts)
  config.setup(opts)
  set_default_keymaps()
end

function M.bootstrap()
  local created_zk_config, migrated_zk_config = notes.bootstrap()
  if config.get().zk.enabled and util.executable(config.get().zk.command) then
    util.run(config.get().zk.command, { "--notebook-dir", notes.root(), "index" }, { cwd = notes.root() }, function(result)
      if result.code == 0 then
        if created_zk_config then
          util.notify("Created notebook structure and indexed it with zk")
        elseif migrated_zk_config then
          util.notify("Removed the invalid local notebook.dir setting and refreshed the zk index")
        else
          util.notify("Refreshed the zk index")
        end
      else
        ui.error_from(result, "zk index")
      end
    end)
  elseif created_zk_config then
    util.notify("Created notebook structure and zk configuration")
  elseif migrated_zk_config then
    util.notify("Removed the invalid local notebook.dir setting")
  else
    util.notify("Notebook structure already exists")
  end
end

function M.note(title)
  if title and title ~= "" then
    notes.create_note(title)
  else
    util.with_input("Note title: ", "", notes.create_note)
  end
end

function M.meeting(title)
  if title and title ~= "" then
    notes.create_meeting(title)
  else
    util.with_input("Meeting title: ", "", notes.create_meeting)
  end
end

function M.journal(date)
  notes.create_journal(date and date ~= "" and date or util.today())
end

function M.task_note(id)
  local function open_note(task_item)
    if task_item then
      notes.create_task_note(task_item, task_source(task_item))
    end
  end

  if id and id ~= "" then
    task.export_one(id, open_note)
    return
  end
  local line_id = notes.current_task()
  if line_id then
    task.export_one(line_id, open_note)
    return
  end
  task.active(function(active)
    if active then
      open_note(active)
    else
      util.with_input("Task ID or UUID: ", "", function(value)
        task.export_one(value, open_note)
      end)
    end
  end)
end

local function create_task_from_line(buffer, line_number, callback)
  local line = vim.api.nvim_buf_get_lines(buffer, line_number - 1, line_number, false)[1] or ""
  if notes.find_task_marker(line) then
    util.notify("Line " .. line_number .. " already has a Taskwarrior UUID", vim.log.levels.WARN)
    callback()
    return
  end
  local description = notes.line_description(line)
  if description == "" or description:match("^#") then
    callback()
    return
  end

  task.add(description, function(task_item)
    if not task_item then
      callback()
      return
    end
    local relative_path = util.current_relative_path(notes.root())
    task.annotate(task_item.uuid, "worknotes: " .. relative_path .. ":" .. line_number, function()
      local current = vim.api.nvim_buf_get_lines(buffer, line_number - 1, line_number, false)[1] or line
      current = notes.with_checkbox(notes.with_task_marker(current, task_item.uuid), false)
      notes.replace_line(buffer, line_number, current)
      util.notify("Created Taskwarrior task: " .. task_item.uuid:sub(1, 8))
      callback()
    end)
  end)
end

function M.task_from_range(start_line, end_line)
  if not task.available() then
    util.notify("Taskwarrior is required for :WorkTaskFromLine", vim.log.levels.ERROR)
    return
  end
  local buffer = vim.api.nvim_get_current_buf()
  local pending = {}
  for line_number = start_line, end_line do
    table.insert(pending, line_number)
  end
  local function next_line()
    local line_number = table.remove(pending, 1)
    if not line_number then
      return
    end
    create_task_from_line(buffer, line_number, next_line)
  end
  next_line()
end

function M.task_toggle()
  local uuid = notes.current_task()
  if not uuid then
    util.notify("No worknotes task marker on this line", vim.log.levels.WARN)
    return
  end
  local buffer = vim.api.nvim_get_current_buf()
  local line_number = vim.api.nvim_win_get_cursor(0)[1]
  task.export_one(uuid, function(task_item)
    if not task_item then
      return
    end
    local action
    local complete
    if task_item.status == "completed" then
      action = "modify status:pending"
      complete = false
    elseif task_item.status == "pending" then
      action = "done"
      complete = true
    else
      util.notify("Cannot toggle task with status: " .. tostring(task_item.status), vim.log.levels.WARN)
      return
    end
    task.run(uuid, action, function(ok)
      if ok then
        local line = vim.api.nvim_buf_get_lines(buffer, line_number - 1, line_number, false)[1]
        if line then
          notes.replace_line(buffer, line_number, notes.with_checkbox(line, complete))
        end
      end
    end)
  end)
end

function M.task_start()
  with_task_id(function(id)
    task.run(id, "start", function(ok)
      if ok then
        util.notify("Started task " .. id:sub(1, 8) .. "; Timewarrior tracking follows your Taskwarrior hook")
      end
    end)
  end)
end

function M.task_stop()
  local id = notes.current_task() or "+ACTIVE"
  task.run(id, "stop", function(ok)
    if ok then
      util.notify("Stopped task tracking")
    end
  end)
end

function M.task_info()
  with_task_id(function(id)
    task.export_one(id, function(task_item)
      if not task_item then
        return
      end
      local lines = {
        "# " .. (task_item.description or "Task"),
        "",
        "- UUID: `" .. task_item.uuid .. "`",
        "- Status: " .. (task_item.status or "unknown"),
      }
      if task_item.project and task_item.project ~= "" then
        table.insert(lines, "- Project: " .. task_item.project)
      end
      if task_item.due then
        table.insert(lines, "- Due: " .. task_item.due)
      end
      if #(task_item.annotations or {}) > 0 then
        table.insert(lines, "")
        table.insert(lines, "## Annotations")
        for _, annotation in ipairs(task_item.annotations) do
          table.insert(lines, "- " .. (annotation.description or ""))
        end
      end
      ui.open_float("Taskwarrior", lines)
    end)
  end)
end

function M.task_edit()
  with_task_id(function(id)
    task.export_one(id, function(task_item)
      if task_item then
        editor.open(task_item)
      end
    end)
  end)
end

function M.task_delete()
  with_task_id(function(id)
    task.export_one(id, function(task_item)
      if not task_item then
        return
      end
      vim.ui.select({ "Cancel", "Delete task" }, {
        prompt = "Delete Taskwarrior task '" .. (task_item.description or id) .. "'?",
      }, function(choice)
        if choice ~= "Delete task" then
          return
        end
        task.delete(id, function(ok)
          if ok then
            util.notify("Deleted task " .. id:sub(1, 8) .. "; use Taskwarrior undo to recover it")
          end
        end)
      end)
    end)
  end)
end

function M.task_source(id)
  local function open_source(task_item)
    if task_item then
      open_task_source(task_item)
    end
  end
  if id and id ~= "" then
    task.export_one(id, open_source)
    return
  end
  with_task_id(function(value)
    task.export_one(value, open_source)
  end)
end

function M.open_task_source_or_note(task_item)
  if not open_task_source(task_item) then
    M.task_note(task_item.uuid)
  end
end

function M.tasks(filter)
  filter = util.trim(filter or "")
  if filter == "" then
    filter = "status:pending"
  end
  task.export(filter, function(tasks)
    if not tasks then
      return
    end
    ui.select(tasks, "Taskwarrior: ", task.format, function(choice)
      if choice then
        M.open_task_source_or_note(choice)
      end
    end)
  end)
end

function M.linked_tasks(filter)
  filter = util.trim(filter or "")
  if filter == "" then
    filter = "status:pending"
  end
  task.export(filter, function(tasks)
    if not tasks then
      return
    end
    local linked = {}
    for _, task_item in ipairs(tasks) do
      if task_source(task_item) then
        table.insert(linked, task_item)
      end
    end
    ui.select(linked, "Worknotes tasks: ", task.format, function(choice)
      if choice then
        M.open_task_source_or_note(choice)
      end
    end)
  end)
end

function M.telescope(kind)
  kind = kind == "" and "notes" or kind
  local pickers = require("worknotes.telescope")
  if kind == "notes" then
    pickers.notes({})
  elseif kind == "meetings" then
    pickers.meetings({})
  elseif kind == "tasks" then
    pickers.tasks({})
  else
    util.notify("Telescope picker must be notes, meetings, or tasks", vim.log.levels.ERROR)
  end
end

local function open_search_result(result)
  if not result then
    return
  end
  local path = result
  if not path:match("^/") then
    path = util.joinpath(notes.root(), path)
  end
  util.open(path)
end

local function select_note_matches(matches, prompt)
  ui.select(matches, prompt or "Notes: ", function(path)
    return path
  end, open_search_result)
end

local function search_with_zk(query)
  local zk = config.get().zk
  util.run(zk.command, {
    "--notebook-dir", notes.root(), "list", "--quiet", "--format", "path", "--match", query,
  }, { cwd = notes.root() }, function(result)
    if result.code ~= 0 then
      ui.error_from(result, "zk search")
      return
    end
    local matches = vim.split(result.stdout, "\n", { plain = true, trimempty = true })
    select_note_matches(matches)
  end)
end

local function search_with_rg(query)
  local rg = config.get().ripgrep.command
  util.run(rg, { "--files-with-matches", "--glob", "*.md", "--", query, notes.root() }, {}, function(result)
    if result.code ~= 0 and result.code ~= 1 then
      ui.error_from(result, "ripgrep search")
      return
    end
    local matches = vim.split(result.stdout, "\n", { plain = true, trimempty = true })
    select_note_matches(matches)
  end)
end

function M.search(query)
  local function run_search(value)
    if config.get().zk.enabled and notes.zk_ready() and util.executable(config.get().zk.command) then
      search_with_zk(value)
    elseif util.executable(config.get().ripgrep.command) then
      search_with_rg(value)
    else
      util.notify("Install zk or ripgrep to search notes", vim.log.levels.ERROR)
    end
  end
  if query and query ~= "" then
    run_search(query)
  else
    util.with_input("Search notes: ", "", run_search)
  end
end

local function pick_note_paths(kind)
  local function on_results(result, prompt)
    if result.code ~= 0 and result.code ~= 1 then
      ui.error_from(result, "Listing notes")
      return
    end
    local matches = vim.split(result.stdout, "\n", { plain = true, trimempty = true })
    select_note_matches(matches, prompt)
  end

  if kind == "meetings" then
    if not util.executable(config.get().ripgrep.command) then
      util.notify("ripgrep is required to browse meetings", vim.log.levels.ERROR)
      return
    end
    util.run(config.get().ripgrep.command, { "--files", "--glob", "*.md", notes.dir("meetings") }, {}, function(result)
      on_results(result, "Meetings: ")
    end)
    return
  end

  if config.get().zk.enabled and notes.zk_ready() and util.executable(config.get().zk.command) then
    util.run(config.get().zk.command, {
      "--notebook-dir", notes.root(), "list", "--quiet", "--format", "path",
    }, { cwd = notes.root() }, function(result)
      on_results(result, "Notes: ")
    end)
  elseif util.executable(config.get().ripgrep.command) then
    util.run(config.get().ripgrep.command, { "--files", "--glob", "*.md", notes.root() }, {}, function(result)
      on_results(result, "Notes: ")
    end)
  else
    util.notify("Install zk or ripgrep to browse notes", vim.log.levels.ERROR)
  end
end

function M.pick(kind)
  kind = kind == "" and "notes" or kind
  if kind == "tasks" then
    M.tasks()
  elseif kind == "notes" or kind == "meetings" then
    pick_note_paths(kind)
  else
    util.notify("Picker must be notes, meetings, or tasks", vim.log.levels.ERROR)
  end
end

function M.refresh_queries()
  local buffer = vim.api.nvim_get_current_buf()
  local lines = vim.api.nvim_buf_get_lines(buffer, 0, -1, false)
  local blocks = {}
  local index = 1
  while index <= #lines do
    local query = lines[index]:match("^%s*<!%-%- worknotes:query (.-) %-%->%s*$")
    if query then
      if lines[index + 1] ~= "<!-- worknotes:generated:start -->" then
        util.notify("Query on line " .. index .. " needs a generated:start marker on the next line", vim.log.levels.WARN)
      else
        local finish = index + 2
        while finish <= #lines and lines[finish] ~= "<!-- worknotes:generated:end -->" do
          finish = finish + 1
        end
        if finish > #lines then
          util.notify("Query on line " .. index .. " has no generated:end marker", vim.log.levels.WARN)
        else
          table.insert(blocks, { query = query, begin = index + 1, finish = finish })
          index = finish
        end
      end
    end
    index = index + 1
  end

  local function refresh(block_index)
    local block = blocks[block_index]
    if not block then
      if #blocks > 0 then
        util.notify("Refreshed " .. #blocks .. " task query block(s)")
      end
      return
    end
    task.export(block.query, function(tasks)
      if not tasks then
        return
      end
      local generated = task.to_markdown(tasks)
      if #generated == 0 then
        generated = { "_No matching tasks._" }
      end
      if vim.api.nvim_buf_is_valid(buffer) then
        vim.api.nvim_buf_set_lines(buffer, block.begin, block.finish - 1, false, generated)
      end
      refresh(block_index - 1)
    end)
  end
  refresh(#blocks)
end

function M.timer(range)
  time.summary(range, function(lines)
    if lines then
      ui.open_float("Timewarrior summary", time.as_markdown(lines), "markdown")
    end
  end)
end

function M.review(period)
  period = period == "" and "week" or (period or "week")
  local starts = { day = "today", week = "sow", month = "som" }
  if not starts[period] then
    util.notify("Review period must be day, week, or month", vim.log.levels.ERROR)
    return
  end
  task.export("status:completed end.after:" .. starts[period], function(completed)
    completed = completed or {}
    task.export("status:pending", function(pending)
      pending = pending or {}
      time.summary(":" .. period, function(time_lines)
        time_lines = time_lines and time.as_markdown(time_lines)
          or { "_Timewarrior is unavailable or returned no data._" }
        local completed_lines = task.to_markdown(completed)
        if #completed == 0 then
          completed_lines = { "_No completed tasks in this period._" }
        end
        local pending_lines = task.to_markdown(pending)
        if #pending == 0 then
          pending_lines = { "_No pending tasks._" }
        end
        notes.open_review(period, completed_lines, pending_lines, time_lines)
      end)
    end)
  end)
end

return M
