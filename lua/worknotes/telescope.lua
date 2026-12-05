local config = require("worknotes.config")
local notes = require("worknotes.notes")
local task = require("worknotes.task")
local util = require("worknotes.util")

local M = {}

local function telescope_dependencies()
  local ok, pickers = pcall(require, "telescope.pickers")
  if not ok then
    util.notify("Telescope is not installed", vim.log.levels.ERROR)
    return nil
  end
  return {
    pickers = pickers,
    finders = require("telescope.finders"),
    actions = require("telescope.actions"),
    action_state = require("telescope.actions.state"),
    conf = require("telescope.config").values,
  }
end

local function note_paths(scope)
  local root = scope == "meetings" and notes.dir("meetings") or notes.root()
  local result
  if scope == "notes" and config.get().zk.enabled and notes.zk_ready() and util.executable(config.get().zk.command) then
    result = util.run_sync(config.get().zk.command, {
      "--notebook-dir", notes.root(), "list", "--quiet", "--format", "path",
    }, { cwd = notes.root() })
  else
    result = util.run_sync(config.get().ripgrep.command, { "--files", "--glob", "*.md", root }, {})
  end
  if result.code ~= 0 and result.code ~= 1 then
    util.notify("Could not list notes: " .. util.trim(result.stderr), vim.log.levels.ERROR)
    return {}
  end
  return vim.split(result.stdout, "\n", { plain = true, trimempty = true })
end

local function to_absolute(path)
  return path:match("^/") and path or util.joinpath(notes.root(), path)
end

local function show_file_picker(title, paths, opts)
  local telescope = telescope_dependencies()
  if not telescope then
    return
  end
  telescope.pickers.new(opts or {}, {
    prompt_title = title,
    finder = telescope.finders.new_table({
      results = paths,
      entry_maker = function(path)
        local absolute = to_absolute(path)
        return {
          value = absolute,
          display = util.relative_path(absolute, notes.root()),
          ordinal = util.relative_path(absolute, notes.root()),
          filename = absolute,
        }
      end,
    }),
    previewer = telescope.conf.file_previewer(opts or {}),
    sorter = telescope.conf.generic_sorter(opts or {}),
    attach_mappings = function(prompt_buffer)
      telescope.actions.select_default:replace(function()
        local selection = telescope.action_state.get_selected_entry()
        telescope.actions.close(prompt_buffer)
        if selection then
          vim.schedule(function()
            util.open(selection.value)
          end)
        end
      end)
      return true
    end,
  }):find()
end

function M.notes(opts)
  show_file_picker("Worknotes", note_paths("notes"), opts)
end

function M.meetings(opts)
  show_file_picker("Worknotes meetings", note_paths("meetings"), opts)
end

function M.tasks(opts)
  local telescope = telescope_dependencies()
  if not telescope then
    return
  end
  opts = opts or {}
  local tasks, error_message = task.export_sync(opts.filter or "status:pending")
  if not tasks then
    util.notify("Could not list Taskwarrior tasks: " .. error_message, vim.log.levels.ERROR)
    return
  end
  telescope.pickers.new(opts, {
    prompt_title = "Taskwarrior",
    finder = telescope.finders.new_table({
      results = tasks,
      entry_maker = function(task_item)
        return {
          value = task_item,
          display = task.format(task_item),
          ordinal = task.format(task_item) .. " " .. task_item.uuid,
        }
      end,
    }),
    sorter = telescope.conf.generic_sorter(opts),
    attach_mappings = function(prompt_buffer)
      telescope.actions.select_default:replace(function()
        local selection = telescope.action_state.get_selected_entry()
        telescope.actions.close(prompt_buffer)
        if selection then
          vim.schedule(function()
            require("worknotes").open_task_source_or_note(selection.value)
          end)
        end
      end)
      return true
    end,
  }):find()
end

return M
