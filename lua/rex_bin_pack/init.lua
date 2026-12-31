local M = {}

local HOME = os.getenv("HOME")

M.root = HOME .. "/.local/share/rex/bin"

local function expand(path)
  return (path:gsub("^~", HOME))
end

local function exists(path)
  local f = io.open(path)
  if f then
    f:close()
    return true
  end
  return false
end

local function run(cmd)
  local r = rex.exec(cmd) or { ok = false, stdout = "", stderr = cmd[1] .. " not found" }
  r.stderr = (r.stderr or ""):gsub("%s+$", "")
  return r
end

local function read_line(path)
  local f = io.open(path)
  if not f then
    return nil
  end
  local line = f:read("*l")
  f:close()
  return line
end

local function warn(spec, msg)
  rex.log("warn", "rex_bin_pack: " .. (spec.name and spec.name .. ": " or "") .. spec.bin .. ": " .. msg)
end

local function bin_path(name, version)
  return M.root .. "/" .. name .. "/" .. version .. "/" .. name
end

local function platform()
  local r = run({ "uname", "-sm" })
  local os_name, arch = r.stdout:match("^(%S+)%s+(%S+)")
  if not r.ok or not os_name then
    return nil
  end
  local archs = { x86_64 = "amd64", aarch64 = "arm64" }
  return os_name:lower() .. "_" .. (archs[arch] or arch)
end

local function sha256(path)
  for _, cmd in ipairs({ { "sha256sum", path }, { "shasum", "-a", "256", path } }) do
    local r = run(cmd)
    if r.ok then
      return r.stdout:match("^(%x+)")
    end
  end
  return nil
end

local function parse_version(version)
  local major, minor, patch = version:match("^(%d+)%.(%d+)%.(%d+)$")
  if not major then
    return nil
  end
  return { tonumber(major), tonumber(minor), tonumber(patch) }
end

local function newer(a, b)
  for i = 1, 3 do
    if a[i] ~= b[i] then
      return a[i] > b[i]
    end
  end
  return false
end

local function installed(name)
  local versions = {}
  local r = run({ "ls", M.root .. "/" .. name })
  for version in r.stdout:gmatch("[^\n]+") do
    if parse_version(version) and exists(bin_path(name, version)) then
      table.insert(versions, version)
    end
  end
  table.sort(versions, function(a, b)
    return newer(parse_version(a), parse_version(b))
  end)
  return versions
end

function M.release_url(spec, version, file)
  local src = spec[1]
  if not src then
    return nil
  end
  local repo = src:match("^https://github%.com/(.+)$") or src:match("^git@github%.com:(.+)$")
  if not repo and src:match("^[%w_.-]+/[%w_.-]+$") then
    repo = src
  end
  if not repo then
    return nil
  end
  return "https://github.com/" .. repo:gsub("%.git$", "") .. "/releases/download/v" .. version .. "/" .. file
end

local function download(url, dest)
  return run({ "curl", "-fsSL", "--connect-timeout", "10", "--max-time", "300", "-o", dest, url })
end

local function install(spec, version)
  local name = spec.bin
  local sums_url = M.release_url(spec, version, "checksums.txt")
  if not sums_url then
    return nil, "no release URL for this source"
  end
  local plat = platform()
  if not plat then
    return nil, "uname failed"
  end
  local file = name .. "_" .. plat .. ".tar.gz"

  local base = M.root .. "/" .. name
  local tmp = base .. "/.download"
  run({ "rm", "-rf", tmp })
  local r = run({ "mkdir", "-p", tmp .. "/out" })
  if not r.ok then
    return nil, r.stderr
  end
  local function fail(msg)
    run({ "rm", "-rf", tmp })
    return nil, msg
  end

  r = download(sums_url, tmp .. "/checksums.txt")
  if not r.ok then
    return fail("download of checksums.txt failed: " .. r.stderr)
  end
  local expected
  local sums = io.open(tmp .. "/checksums.txt")
  if not sums then
    return fail("checksums.txt is missing after the download")
  end
  for line in sums:lines() do
    local sum, listed = line:match("^(%x+)%s+%*?(%S+)$")
    if listed == file then
      expected = sum
    end
  end
  sums:close()
  if not expected then
    return fail(file .. " is not in checksums.txt")
  end
  r = download(M.release_url(spec, version, file), tmp .. "/" .. file)
  if not r.ok then
    return fail("download of " .. file .. " failed: " .. r.stderr)
  end
  if sha256(tmp .. "/" .. file) ~= expected:lower() then
    return fail("checksum mismatch for " .. file)
  end

  r = run({ "tar", "-xzf", tmp .. "/" .. file, "-C", tmp .. "/out" })
  if not r.ok then
    return fail("extract failed: " .. r.stderr)
  end
  if not exists(tmp .. "/out/" .. name) then
    return fail(file .. " does not contain " .. name)
  end
  run({ "rm", "-rf", base .. "/" .. version })
  r = run({ "mv", tmp .. "/out", base .. "/" .. version })
  run({ "rm", "-rf", tmp })
  if not r.ok then
    return nil, r.stderr
  end
  for _, old in ipairs(installed(name)) do
    if old ~= version then
      run({ "rm", "-rf", base .. "/" .. old })
    end
  end
  return bin_path(name, version)
end

function M.ensure(spec, dir)
  local name = spec.bin
  if spec.dir and dir == expand(spec.dir) and exists(dir .. "/bin/" .. name) then
    return dir .. "/bin/" .. name
  end

  local reason
  local version = read_line(dir .. "/lua/" .. name .. "/VERSION")
  if not version then
    reason = "lua/" .. name .. "/VERSION not found"
  elseif not parse_version(version) then
    reason = "invalid version: " .. version
  else
    local path = bin_path(name, version)
    if exists(path) then
      return path
    end
    path, reason = install(spec, version)
    if path then
      return path
    end
  end

  local fallback = installed(name)[1]
  warn(spec, reason .. (fallback and "; using " .. fallback or ""))
  return fallback and bin_path(name, fallback)
end

return M
