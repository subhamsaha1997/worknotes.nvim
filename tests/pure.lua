-- Runs the pure Markdown helpers without Neovim. The main suite in tests/run.lua
-- is deliberately executed inside Neovim because it exercises the real runtime.
local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local result = {}
  for key, item in pairs(value) do
    result[key] = copy(item)
  end
  return result
end

vim = {
  fn = {
    expand = function(value)
      return value
    end,
    fnamemodify = function(value)
      return value
    end,
  },
  deepcopy = copy,
  fs = {
    joinpath = function(...)
      return table.concat({ ... }, "/")
    end,
  },
}

package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local util = require("worknotes.util")
local notes = require("worknotes.notes")
local time = require("worknotes.time")
local worknotes = require("worknotes")

local function assert_equal(actual, expected, message)
  if actual ~= expected then
    error((message or "unexpected value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
  end
end

local uuid = "01234567-89ab-cdef-0123-456789abcdef"

assert_equal(util.slug("  Research / Monitoring!  "), "research-monitoring", "slug")
assert_equal(util.find_uuid("Created task " .. uuid), uuid, "uuid extraction")
assert_equal(notes.find_task_marker("- [ ] Write <!-- worknotes:task " .. uuid .. " -->"), uuid, "worknotes marker")
assert_equal(notes.find_task_marker("- [ ] Write <!-- tw:" .. uuid .. " -->"), uuid, "tw marker")
assert_equal(notes.line_description("- [ ] Run simulation <!-- worknotes:task " .. uuid .. " -->"), "Run simulation", "description")
local source_path, source_line = notes.parse_task_source("meetings/2026-12-05--advisor.md:42")
assert_equal(source_path, "meetings/2026-12-05--advisor.md", "task source path")
assert_equal(source_line, 42, "task source line")
assert_equal(notes.parse_task_source("notes/undated.md"), "notes/undated.md", "task source without line")

local time_markdown = time.as_markdown({ "Wk  Date       Total", "W48  2026-12-05  01:30:00" })
assert_equal(time_markdown[1], "```text", "time summary opening fence")
assert_equal(time_markdown[2], "Wk  Date       Total", "time summary content")
assert_equal(time_markdown[4], "```", "time summary closing fence")

local clues = {}
worknotes.add_clues(clues)
worknotes.add_clues(clues)
assert_equal(#clues, 2, "worknotes clue count")
assert_equal(clues[1].keys, "<leader>w", "normal worknotes clue")
assert_equal(clues[2].mode, "x", "visual worknotes clue")

local checked = notes.with_checkbox("- Draft <!-- worknotes:task " .. uuid .. " -->", true)
assert(checked:match("%[x%]"), "checkbox was not added")
assert_equal(notes.find_task_marker(checked), uuid, "marker preserved")

print("pure helper tests passed")
