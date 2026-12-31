local M = {}

local HOME = os.getenv("HOME")

M.root = HOME .. "/.local/share/rex/plugins"
M.bin_root = HOME .. "/.local/share/rex/bin"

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

local function git(args)
  local cmd = { "git" }
  for _, a in ipairs(args) do
    table.insert(cmd, a)
  end
  return run(cmd)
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
  rex.log("warn", "rex_pack: " .. spec.name .. ": " .. msg)
end

local function url_of(spec)
  local src = spec[1]
  if src:match("^[%w.+-]+://") or src:match("^git@") or src:sub(1, 1) == "/" then
    return src
  end
  return "https://github.com/" .. src .. ".git"
end

local function head_of(path)
  return read_line(path .. "/.git/HEAD")
end

local function normalize(spec)
  if type(spec) == "string" then
    spec = { spec }
  end
  if not spec.name then
    spec.name = (spec[1] or spec.dir):gsub("%.git$", ""):match("([^/]+)$")
  end
  return spec
end

local function marker(path)
  return path .. "/.git/rex_pack_rev"
end

local function applied(path)
  local f = io.open(marker(path))
  if not f then
    return nil
  end
  local rev, head = f:read("*l"), f:read("*l")
  f:close()
  return rev, head
end

local function record(path, rev)
  local f = io.open(marker(path), "w")
  if f then
    f:write(rev, "\n", head_of(path) or "", "\n")
    f:close()
  end
end

local function sparse(path)
  for _, name in ipairs({ "config.worktree", "config" }) do
    local f = io.open(path .. "/.git/" .. name)
    if f then
      local config = f:read("*a"):lower()
      f:close()
      if config:find("sparsecheckout%s*=%s*true") then
        return true
      end
    end
  end
  return false
end

function M.include(path, subdir)
  if not sparse(path) then
    return
  end
  local f = io.open(path .. "/.git/info/sparse-checkout")
  if not f then
    return
  end
  local pattern = "/" .. subdir .. "/"
  local content = f:read("*a")
  f:close()
  for line in content:gmatch("[^\n]+") do
    if line == pattern then
      return
    end
  end
  git({ "-C", path, "sparse-checkout", "add", "--skip-checks", pattern })
end

function M.ensure(spec)
  spec = normalize(spec)
  if spec.dir then
    local dir = expand(spec.dir)
    if exists(dir) then
      return dir
    end
    if not spec[1] then
      warn(spec, "dir not found: " .. dir)
      return nil
    end
  end

  local path = M.root .. "/" .. spec.name
  if not exists(path) then
    local args = { "clone", "--filter=blob:none", url_of(spec), path }
    if spec.subdir then
      table.insert(args, 2, "--no-checkout")
    end
    local r = git(args)
    if not r.ok then
      warn(spec, "clone failed: " .. r.stderr)
      return nil
    end
    if spec.subdir then
      git({ "-C", path, "sparse-checkout", "set", "--no-cone", "--skip-checks", "/" .. spec.subdir .. "/" })
      if not spec.rev then
        git({ "-C", path, "reset", "--quiet", "--hard" })
      end
    end
  end

  if spec.subdir then
    M.include(path, spec.subdir)
  elseif sparse(path) then
    git({ "-C", path, "sparse-checkout", "disable" })
  end

  local last_rev, last_head = applied(path)
  if spec.rev and not (last_rev == spec.rev and last_head == head_of(path)) then
    local r = git({ "-C", path, "checkout", "--quiet", "--detach", spec.rev })
    if not r.ok then
      git({ "-C", path, "fetch", "--quiet", "--tags", "origin" })
      r = git({ "-C", path, "checkout", "--quiet", "--detach", spec.rev })
    end
    if r.ok then
      record(path, spec.rev)
    else
      warn(spec, "checkout " .. spec.rev .. " failed: " .. r.stderr)
    end
  end
  return path
end

local function bin_path(name, version)
  return M.bin_root .. "/" .. name .. "/" .. version .. "/" .. name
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
  local r = run({ "ls", M.bin_root .. "/" .. name })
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
  if not spec[1] then
    return nil
  end
  local src = url_of(spec)
  local repo = src:match("^https://github%.com/(.+)$") or src:match("^git@github%.com:(.+)$")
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

  local base = M.bin_root .. "/" .. name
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

function M.bin(spec, dir)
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
  warn(spec, "bin " .. name .. ": " .. reason .. (fallback and "; using " .. fallback or ""))
  return fallback and bin_path(name, fallback)
end

function M.add_path(dir)
  local entry = dir .. "/lua/?.lua;" .. dir .. "/lua/?/init.lua;"
  if not package.path:find(entry, 1, true) then
    package.path = entry .. package.path
  end
end

function M.setup(specs)
  local loaded = {}
  local revs = {}
  for _, s in ipairs(specs) do
    local spec = normalize(s)
    if spec.rev and revs[spec.name] and revs[spec.name] ~= spec.rev then
      warn(spec, "ignoring rev " .. spec.rev .. ": the clone is already at " .. revs[spec.name])
      spec.rev = nil
    end
    revs[spec.name] = revs[spec.name] or spec.rev
    local dir = M.ensure(spec)
    if dir then
      M.add_path(dir)
      loaded[spec.name] = dir
      local opts = spec.opts or {}
      if spec.bin then
        local with_bin = { bin = M.bin(spec, dir) }
        for k, v in pairs(opts) do
          with_bin[k] = v
        end
        opts = with_bin
      end
      if spec.main then
        local ok, err = pcall(function()
          local mod = require(spec.main)
          if mod.setup then
            mod.setup(opts)
          end
        end)
        if not ok then
          warn(spec, "load failed: " .. tostring(err))
        end
      end
    end
  end
  return loaded
end

function M.update(specs)
  for _, s in ipairs(specs) do
    local spec = normalize(s)
    local path = M.root .. "/" .. spec.name
    if not spec.rev and exists(path) then
      local r = git({ "-C", path, "pull", "--quiet", "--ff-only" })
      if not r.ok then
        warn(spec, "pull failed: " .. r.stderr)
      end
    end
  end
end

return M
