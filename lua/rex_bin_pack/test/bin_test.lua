package.path = "@REPO@/lua/?/init.lua;" .. package.path
local bins = require("rex_bin_pack")

local failures = 0
local function check(name, cond)
  if cond then
    print("ok   " .. name)
  else
    failures = failures + 1
    print("FAIL " .. name)
  end
end

local function read(path)
  local f = io.open(path)
  if not f then
    return nil
  end
  local s = f:read("*a")
  f:close()
  return s
end

local function exists(path)
  local f = io.open(path)
  if f then
    f:close()
  end
  return f ~= nil
end

check(
  "release_url points at the GitHub release of the tag",
  bins.release_url({ "o/r" }, "1.2.3", "f.tar.gz") == "https://github.com/o/r/releases/download/v1.2.3/f.tar.gz"
)
check(
  "release_url accepts a GitHub clone URL",
  bins.release_url({ "https://github.com/o/r.git" }, "1.2.3", "f")
    == "https://github.com/o/r/releases/download/v1.2.3/f"
)
check("release_url is nil for other sources", bins.release_url({ "file:///tmp/r" }, "1.2.3", "f") == nil)

bins.root = "@WORK@/bin"
rawset(bins, "release_url", function(_, version, file)
  return "file://@WORK@/releases/v" .. version .. "/" .. file
end)

local installed = "@WORK@/bin/hello/1.2.3/hello"
check(
  "downloads the release for the plugin's VERSION",
  bins.ensure({ bin = "hello" }, "@WORK@/released") == installed and exists(installed)
)
check("installs an executable", rex.exec({ installed }).stdout == "1.2.3\n")
check("leaves no download directory behind", not exists("@WORK@/bin/hello/.download"))

require("rex_pack").setup({
  { dir = "@WORK@/released", name = "released", main = "hello", bin = "hello", opts = { word = "hi" } },
})
check("rex_pack passes the path to setup with the other opts", read("@WORK@/setup.out") == "hi " .. installed)

check(
  "falls back to the newest installed version on a checksum mismatch",
  bins.ensure({ name = "tampered", bin = "hello" }, "@WORK@/tampered") == installed
)
check("does not install a file that fails the checksum", not exists("@WORK@/bin/hello/2.0.0"))
check(
  "falls back to the newest installed version when the download fails",
  bins.ensure({ name = "unreleased", bin = "hello" }, "@WORK@/unreleased") == installed
)
check(
  "prefers a local build in dir",
  bins.ensure({ dir = "@WORK@/dev", bin = "hello" }, "@WORK@/dev") == "@WORK@/dev/bin/hello"
)
check("ignores a local build outside dir", bins.ensure({ bin = "hello" }, "@WORK@/dev") == installed)
check("installs a new version", bins.ensure({ bin = "hello" }, "@WORK@/upgraded") == "@WORK@/bin/hello/1.10.0/hello")
check("removes the old versions after an install", not exists("@WORK@/bin/hello/1.2.3"))
rex.exec({ "rm", "-rf", "@WORK@/bin" })
check(
  "returns nil without raising when VERSION is missing",
  bins.ensure({ bin = "hello" }, "@WORK@/unversioned") == nil
)

if failures > 0 then
  error(failures .. " test(s) failed")
end
