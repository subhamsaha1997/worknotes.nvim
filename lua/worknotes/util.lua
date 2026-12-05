local M = {}

function M.notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "worknotes.nvim" })
end

function M.trim(value)
  return (value or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

function M.slug(value)
  value = M.trim(value):lower()
  value = value:gsub("[^%w]+", "-"):gsub("^-+", ""):gsub("-+$", "")
  return value ~= "" and value or "untitled"
end

function M.today()
  return os.date("%Y-%m-%d")
end

function M.timestamp()
  return os.date("%Y-%m-%d %H:%M")
end

function M.split_words(value)
  local parts = {}
  for word in (value or ""):gmatch("%S+") do
    table.insert(parts, word)
  end
  return parts
end

function M.executable(command)
  return vim.fn.executable(command) == 1
end

function M.joinpath(...)
  return vim.fs.joinpath(...)
end

function M.ensure_dir(path)
  if vim.fn.isdirectory(path) == 0 then
    vim.fn.mkdir(path, "p")
  end
end

function M.relative_path(path, root)
  local normalized_path = vim.fn.fnamemodify(path, ":p")
  local normalized_root = vim.fn.fnamemodify(root, ":p"):gsub("/$", "")
  if normalized_path:sub(1, #normalized_root + 1) == normalized_root .. "/" then
    return normalized_path:sub(#normalized_root + 2)
  end
  return normalized_path
end

function M.current_relative_path(root)
  local name = vim.api.nvim_buf_get_name(0)
  if name == "" then
    return "[unnamed buffer]"
  end
  return M.relative_path(name, root)
end

function M.run(command, args, opts, callback)
  opts = opts or {}
  if not M.executable(command) then
    callback({ code = 127, stdout = "", stderr = command .. " is not executable" })
    return
  end

  local argv = { command }
  vim.list_extend(argv, args or {})
  vim.system(argv, {
    cwd = opts.cwd,
    text = true,
    env = opts.env,
  }, function(result)
    vim.schedule(function()
      callback(result)
    end)
  end)
end

function M.run_sync(command, args, opts)
  opts = opts or {}
  if not M.executable(command) then
    return { code = 127, stdout = "", stderr = command .. " is not executable" }
  end
  local argv = { command }
  vim.list_extend(argv, args or {})
  return vim.system(argv, { cwd = opts.cwd, text = true, env = opts.env }):wait()
end

function M.decode_json(value)
  local ok, decoded = pcall(vim.json.decode, value)
  if not ok then
    return nil, decoded
  end
  return decoded
end

function M.is_uuid(value)
  if type(value) ~= "string" or #value ~= 36 then
    return false
  end
  if value:sub(9, 9) ~= "-" or value:sub(14, 14) ~= "-" or value:sub(19, 19) ~= "-" or value:sub(24, 24) ~= "-" then
    return false
  end
  local compact = value:gsub("-", "")
  return compact:match("^[0-9a-fA-F]+$") ~= nil
end

function M.find_uuid(value)
  if type(value) ~= "string" then
    return nil
  end
  for candidate in value:gmatch("[0-9a-fA-F%-]+") do
    if M.is_uuid(candidate) then
      return candidate
    end
  end
  return nil
end

function M.write_if_missing(path, content)
  if vim.uv.fs_stat(path) then
    return false
  end
  M.ensure_dir(vim.fn.fnamemodify(path, ":h"))
  vim.fn.writefile(content, path)
  return true
end

function M.open(path)
  vim.cmd.edit(vim.fn.fnameescape(path))
end

function M.unique_path(path)
  if not vim.uv.fs_stat(path) then
    return path
  end
  local base = path:gsub("%.([^.]+)$", "")
  local extension = path:match("%.([^.]+)$") or ""
  for index = 2, 999 do
    local candidate = string.format("%s-%d.%s", base, index, extension)
    if not vim.uv.fs_stat(candidate) then
      return candidate
    end
  end
  error("could not find a unique note name")
end

function M.with_input(prompt, default, callback)
  vim.ui.input({ prompt = prompt, default = default }, function(value)
    value = M.trim(value)
    if value ~= "" then
      callback(value)
    end
  end)
end

return M
