local M = {}

local HOME = os.getenv("HOME")

function M.expand(path)
  return (path:gsub("^~", HOME))
end

function M.exists(path)
  local f = io.open(path)
  if f then
    f:close()
    return true
  end
  return false
end

function M.run(cmd)
  local r = rex.exec(cmd) or { ok = false, stdout = "", stderr = cmd[1] .. " not found" }
  r.stderr = (r.stderr or ""):gsub("%s+$", "")
  return r
end

function M.read_line(path)
  local f = io.open(path)
  if not f then
    return nil
  end
  local line = f:read("*l")
  f:close()
  return line
end

return M
