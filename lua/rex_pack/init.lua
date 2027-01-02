local util = require("rex_plugins.util")

local M = {}

local expand, exists, run, read_line = util.expand, util.exists, util.run, util.read_line

M.root = expand("~/.local/share/rex/plugins")

local function git(args)
  local cmd = { "git" }
  for _, a in ipairs(args) do
    table.insert(cmd, a)
  end
  return run(cmd)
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

local function patterns(subdir)
  return { "/" .. subdir .. "/", "/VERSION" }
end

function M.include(path, subdir)
  if not sparse(path) then
    return
  end
  local f = io.open(path .. "/.git/info/sparse-checkout")
  if not f then
    return
  end
  local present = {}
  for line in f:lines() do
    present[line] = true
  end
  f:close()
  local args = { "-C", path, "sparse-checkout", "add", "--skip-checks" }
  for _, pattern in ipairs(patterns(subdir)) do
    if not present[pattern] then
      table.insert(args, pattern)
    end
  end
  if #args > 5 then
    git(args)
  end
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
      local args = { "-C", path, "sparse-checkout", "set", "--no-cone", "--skip-checks" }
      for _, pattern in ipairs(patterns(spec.subdir)) do
        table.insert(args, pattern)
      end
      git(args)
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
      if spec.main then
        local ok, err = pcall(function()
          local opts = {}
          for k, v in pairs(spec.opts or {}) do
            opts[k] = v
          end
          if spec.bin then
            opts.bin = require("rex_bin_pack").ensure(spec, dir)
          end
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
