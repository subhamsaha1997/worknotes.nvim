# worknotes.nvim

`worknotes.nvim` is a dependency-free Neovim workflow for Markdown meeting notes,
journals, Taskwarrior tasks, and Timewarrior review. It keeps each system in its
proper lane:

- Markdown is the durable record of meetings, thinking, and context.
- Taskwarrior is the sole authority for task state.
- Timewarrior is the authority for time intervals.
- `zk`, when installed, indexes and searches the notebook.

The plugin has no Neovim-plugin dependencies. It uses `task`, `timew`, `zk`, and
`rg` only when the relevant command is available.

## Requirements

- Neovim 0.10 or newer.
- [Taskwarrior](https://taskwarrior.org/) for task commands.
- [Timewarrior](https://timewarrior.net/) for the optional time summary.
- [zk](https://github.com/zk-org/zk) for indexed note search; `rg` is used as a
  fallback.

To have `:WorkTaskStart` and `:WorkTaskStop` track time, install Timewarrior's
standard Taskwarrior `on-modify.timewarrior` hook. Worknotes deliberately starts
and stops Taskwarrior tasks rather than opening a second, competing timer.

## Install

### Neovim's built-in package manager (`vim.pack`)

With Neovim 0.12 or newer, add this to `init.lua`:

```lua
vim.pack.add({
  { src = "https://github.com/subhamsaha1997/worknotes.nvim" },
})

require("worknotes").setup({
  root = vim.fn.expand("~/notes"),
})
```

`vim.pack` uses Git and manages its own plugin directory. Update managed plugins
later with `:packupdate`.

### lazy.nvim

```lua
{
  "subhamsaha1997/worknotes.nvim",
  opts = {
    root = vim.fn.expand("~/notes"),
  },
}
```

For another package manager, add the repository to Neovim's `runtimepath` and
call `require("worknotes").setup(...)` after it loads.

Run `:checkhealth worknotes` after installation.

## Fast path

1. Run `:WorkBootstrap` once to create the notebook directories and a minimal
   `.zk/config.toml` without overwriting an existing zk configuration.
   It also removes the invalid local `notebook.dir` section produced by early
   Worknotes releases, then refreshes the zk index.
2. Run `:WorkMeeting advisor` and write the meeting notes.
3. Put the cursor on an actionable list item and run `:WorkTaskFromLine`.
4. Start it later with `:WorkTaskStart`; stop it with `:WorkTaskStop`.
5. Use `:WorkJournal` each day and `:WorkReview week` at the end of the week.

The task line receives a stable UUID marker, for example:

```markdown
- [ ] Run the robustness experiment <!-- worknotes:task 20d69a90-... -->
```

Taskwarrior is still the authority. `:WorkTaskToggle` sends the transition to
Taskwarrior first and changes the Markdown checkbox only after the command
succeeds. This intentionally avoids ambiguous bidirectional file-sync rules.

## Commands

| Command | Purpose |
| --- | --- |
| `:WorkBootstrap` | Create the notebook structure and minimal zk configuration, then refresh the zk index. |
| `:WorkNote [title]` | Create a general note. |
| `:WorkMeeting [title]` | Create a dated meeting note. |
| `:WorkJournal [YYYY-MM-DD]` | Open or create a daily journal. |
| `:WorkTask [id-or-uuid]` | Open/create the Markdown context note for a task. |
| `:WorkTaskFromLine` | Create a Taskwarrior task from the current/selected line. |
| `:WorkTaskToggle` | Complete or reopen the task referenced on the current line. |
| `:WorkTaskStart` / `:WorkTaskStop` | Start/stop the linked task through Taskwarrior. |
| `:WorkTaskInfo` | Display exported Taskwarrior metadata for the linked task. |
| `:WorkTaskEdit` | Edit description, project, due date, priority, and tags in a temporary buffer. Write it to apply. |
| `:WorkTaskDelete` | Confirm in Neovim, then delete one exact task through Taskwarrior. |
| `:WorkTaskSource [id-or-uuid]` | Open the Markdown source recorded for a Worknotes task and place the cursor on its UUID marker. |
| `:WorkTasks [filter]` | Browse a Taskwarrior filter (default: open tasks). Selecting a linked task opens its Markdown source; other tasks open their context note. |
| `:WorkLinkedTasks [filter]` | Browse only tasks created from Worknotes lines (default: open tasks), then open their source line. |
| `:WorkPick [notes\|meetings\|tasks]` | Browse notes, meeting notes, or pending tasks through `vim.ui.select`. |
| `:WorkTelescope [notes\|meetings\|tasks]` | Open the corresponding optional Telescope picker. |
| `:WorkSearch [query]` | Search notes with `zk` or `rg`. |
| `:WorkQuery` | Refresh generated Taskwarrior query blocks in the current note. |
| `:WorkTimer [range]` | Show a Markdown-formatted `timew summary` for a range, default `:day`. |
| `:WorkReview [day|week|month]` | Show a Markdown-formatted, centered floating scratch buffer with task and time snapshots. It is never written to disk. |

Visual mode is supported by `:WorkTaskFromLine`; it creates one Taskwarrior task
for each nonblank selected line.

After `:WorkTasks` or `:WorkLinkedTasks` opens a source line, edit its Markdown
normally, or use `:WorkTaskEdit` and `:WorkTaskDelete` while the cursor is on its
UUID marker to change or remove the Taskwarrior task.

## Picker integration

Worknotes uses Neovim's `vim.ui.select` for its default task and note menus.
That means your configured UI provider is used automatically: with `mini.pick`
set up, `:WorkPick notes`, `:WorkPick meetings`, and `:WorkPick tasks` use its
fuzzy picker; without it, Neovim's normal selection UI is used.

This is the recommended common workflow. Telescope remains optional for users
who prefer its preview-oriented pickers.

## Keymaps and MiniClue

Default mappings are opt-in and live under `<leader>w`. They already carry
mapping descriptions, so MiniClue displays each command after you enter the
group. Add the group label to your existing clues table like this:

```lua
local worknotes = require("worknotes")

worknotes.setup({
  root = vim.fn.expand("~/notes"),
  keymaps = { enabled = true, prefix = "<Leader>w" },
})

worknotes.add_clues(Config.leader_group_clues)
```

This appends normal- and visual-mode `<Leader>w` clues named `+Worknotes` and
does nothing when it is called more than once. It deliberately only updates the
clues table you pass in, so group ownership stays in your Neovim configuration.

The available normal-mode mappings are meeting (`wm`), journal (`wj`), note
(`wn`), task from line (`wa`), task toggle/edit/delete (`wt`/`we`/`wd`), start
and stop (`ws`/`wS`), open task source (`wo`), browse open/linked tasks
(`ww`/`wl`), search (`wf`), pick (`wp`), task query refresh (`wq`), and weekly
review (`wr`). `wa` is also available in visual mode.

## Markdown summaries

Reviews and Timewarrior summaries are Markdown scratch buffers. Timewarrior's
terminal-style output is fenced as `text`, preserving its table layout in a
renderer. Both scratch buffers have `filetype=markdown`; Worknotes does not
call or depend on any Markdown preview plugin, so you can use whichever
renderer or preview command you prefer.

## Telescope (optional)

If you use `telescope.nvim`, Worknotes provides a first-class extension for
fuzzy-searching every note, only meeting notes, or pending Taskwarrior tasks.
Telescope itself also requires `plenary.nvim`.

```lua
require("telescope").load_extension("worknotes")
```

Then use:

```vim
:Telescope worknotes notes
:Telescope worknotes meetings
:Telescope worknotes tasks
```

`<CR>` opens the selected note or linked task's source line; tasks without a
source annotation open their context note. The same pickers are available
without loading the extension as `:WorkTelescope notes`, `:WorkTelescope
meetings`, and `:WorkTelescope tasks`.

## Note conventions

Worknotes uses normal Markdown plus small HTML comments. Nothing needs a custom
filetype, and every note remains pleasant to edit without the plugin.

```markdown
<!-- worknotes:query project:research status:pending -->
<!-- worknotes:generated:start -->
- [ ] Generated task line <!-- worknotes:task 20d69a90-... -->
<!-- worknotes:generated:end -->
```

`WorkQuery` only changes the content between the generated delimiters. Do not
edit that range by hand; keep your own narrative and action items outside it.

Each task can also have a dedicated context note under `tasks/<uuid>.md`. The
note has a `task_uuid` frontmatter property, and its opening section links back
to the source location when Worknotes created the task from a note.

## Configuration

```lua
require("worknotes").setup({
  root = vim.fn.expand("~/notes"),
  task = { command = "task", default_project = "research" },
  timew = { command = "timew" },
  zk = { command = "zk", enabled = true },
  keymaps = {
    enabled = true,
    prefix = "<leader>w",
    group_name = "Worknotes",
  },
})
```

See `:help worknotes.nvim` for the complete option list, templates, keymaps, and
Timewarrior integration notes.

## Design constraints

- It never parses Taskwarrior's human-readable reports: it uses `task … export`.
- It stores permanent UUIDs, never ephemeral Taskwarrior numeric IDs.
- It does not create, modify, or install Taskwarrior hooks automatically.
- It does not depend on Telescope, fzf, zk-nvim, or a Markdown rendering plugin.

## Development

```sh
make test
```

The test suite uses only Neovim's built-in Lua runtime:

```sh
nvim --headless -u tests/minimal_init.lua -c "lua require('tests.run')" -c qa
```
