local failures = {}

local function test(name, callback)
  local ok, err = pcall(callback)
  if ok then
    print("ok - " .. name)
  else
    table.insert(failures, name .. ": " .. tostring(err))
  end
end

local util = require("worknotes.util")
local notes = require("worknotes.notes")

test("slugifies titles", function()
  assert(util.slug("  Research / Monitoring!  ") == "research-monitoring")
end)

test("recognizes a worknotes marker", function()
  local uuid = "01234567-89ab-cdef-0123-456789abcdef"
  assert(notes.find_task_marker("- [ ] Write <!-- worknotes:task " .. uuid .. " -->") == uuid)
end)

test("recognizes a tw marker", function()
  local uuid = "01234567-89ab-cdef-0123-456789abcdef"
  assert(notes.find_task_marker("- [ ] Write <!-- tw:" .. uuid .. " -->") == uuid)
end)

test("adds a checkbox without discarding marker", function()
  local uuid = "01234567-89ab-cdef-0123-456789abcdef"
  local line = "- Draft <!-- worknotes:task " .. uuid .. " -->"
  local checked = notes.with_checkbox(line, true)
  assert(checked:match("%[x%]"))
  assert(notes.find_task_marker(checked) == uuid)
end)

test("strips list syntax and marker from task description", function()
  local uuid = "01234567-89ab-cdef-0123-456789abcdef"
  local line = "- [ ] Run simulation <!-- worknotes:task " .. uuid .. " -->"
  assert(notes.line_description(line) == "Run simulation")
end)

if #failures > 0 then
  error(table.concat(failures, "\n"))
end
