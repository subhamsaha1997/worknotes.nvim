if vim.g.loaded_worknotes then
  return
end
vim.g.loaded_worknotes = 1

vim.api.nvim_create_user_command("WorkBootstrap", function()
  require("worknotes").bootstrap()
end, { desc = "Create the worknotes notebook structure" })

vim.api.nvim_create_user_command("WorkNote", function(opts)
  require("worknotes").note(opts.args)
end, { nargs = "*", desc = "Create a work note" })

vim.api.nvim_create_user_command("WorkMeeting", function(opts)
  require("worknotes").meeting(opts.args)
end, { nargs = "*", desc = "Create a meeting note" })

vim.api.nvim_create_user_command("WorkJournal", function(opts)
  require("worknotes").journal(opts.args)
end, { nargs = "?", desc = "Open a daily journal" })

vim.api.nvim_create_user_command("WorkTask", function(opts)
  require("worknotes").task_note(opts.args)
end, { nargs = "?", desc = "Open the note for a Taskwarrior task" })

vim.api.nvim_create_user_command("WorkTaskFromLine", function(opts)
  require("worknotes").task_from_range(opts.line1, opts.line2)
end, { range = true, desc = "Create Taskwarrior task(s) from note line(s)" })

vim.api.nvim_create_user_command("WorkTaskToggle", function()
  require("worknotes").task_toggle()
end, { desc = "Toggle the Taskwarrior task on this line" })

vim.api.nvim_create_user_command("WorkTaskStart", function()
  require("worknotes").task_start()
end, { desc = "Start the current Taskwarrior task" })

vim.api.nvim_create_user_command("WorkTaskStop", function()
  require("worknotes").task_stop()
end, { desc = "Stop the current Taskwarrior task" })

vim.api.nvim_create_user_command("WorkTaskInfo", function()
  require("worknotes").task_info()
end, { desc = "Show Taskwarrior task information" })

vim.api.nvim_create_user_command("WorkTaskEdit", function()
  require("worknotes").task_edit()
end, { desc = "Edit a Taskwarrior task" })

vim.api.nvim_create_user_command("WorkTaskDelete", function()
  require("worknotes").task_delete()
end, { desc = "Delete a Taskwarrior task" })

vim.api.nvim_create_user_command("WorkTaskSource", function(opts)
  require("worknotes").task_source(opts.args)
end, { nargs = "?", desc = "Open a task's Worknotes source" })

vim.api.nvim_create_user_command("WorkTasks", function(opts)
  require("worknotes").tasks(opts.args)
end, { nargs = "*", desc = "Browse Taskwarrior tasks" })

vim.api.nvim_create_user_command("WorkLinkedTasks", function(opts)
  require("worknotes").linked_tasks(opts.args)
end, { nargs = "*", desc = "Browse Worknotes-linked tasks" })

vim.api.nvim_create_user_command("WorkTelescope", function(opts)
  require("worknotes").telescope(opts.args)
end, {
  nargs = "?",
  complete = function()
    return { "notes", "meetings", "tasks" }
  end,
  desc = "Open a worknotes Telescope picker",
})

vim.api.nvim_create_user_command("WorkSearch", function(opts)
  require("worknotes").search(opts.args)
end, { nargs = "*", desc = "Search work notes" })

vim.api.nvim_create_user_command("WorkPick", function(opts)
  require("worknotes").pick(opts.args)
end, {
  nargs = "?",
  complete = function()
    return { "notes", "meetings", "tasks" }
  end,
  desc = "Browse worknotes through vim.ui.select",
})

vim.api.nvim_create_user_command("WorkQuery", function()
  require("worknotes").refresh_queries()
end, { desc = "Refresh generated Taskwarrior query blocks" })

vim.api.nvim_create_user_command("WorkTimer", function(opts)
  require("worknotes").timer(opts.args)
end, { nargs = "?", desc = "Show Timewarrior summary" })

vim.api.nvim_create_user_command("WorkReview", function(opts)
  require("worknotes").review(opts.args)
end, { nargs = "?", complete = function()
  return { "day", "week", "month" }
end, desc = "Show a work review in a floating scratch buffer" })
