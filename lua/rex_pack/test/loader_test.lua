package.path = "@REPO@/lua/?/init.lua;" .. package.path
local plugins = require("rex_pack")
plugins.root = "@WORK@/plugins"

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

local src = "file://@WORK@/src"

local loaded = plugins.setup({ { src, name = "hello", main = "hello", opts = { word = "hi" } } })
check("clones and loads", loaded.hello == "@WORK@/plugins/hello")
check("calls setup with opts", read("@WORK@/setup.out") == "hi")

plugins.ensure({ src, name = "hello", rev = "@FIRST@" })
check("checks out rev", read("@WORK@/plugins/hello/.git/HEAD"):match("^@FIRST@") ~= nil)

local dir = plugins.ensure({ src, name = "hello", dir = "@WORK@/src" })
check("prefers existing dir", dir == "@WORK@/src")

local fallback = plugins.ensure({ src, name = "hello", dir = "@WORK@/none" })
check("falls back to clone when dir is missing", fallback == "@WORK@/plugins/hello")

check("returns nil without raising when clone fails", plugins.ensure({ "file://@WORK@/none", name = "none" }) == nil)

local bad = plugins.setup({ { src, name = "hello", main = "no_such_module" } })
check("keeps going when main fails to load", bad.hello ~= nil)

local multi = plugins.setup({
  { src, name = "hello", main = "hello", opts = { word = "one" } },
  { src, name = "hello", main = "hello", opts = { word = "two" } },
})
check("shares one clone across modules of the same repo", multi.hello == "@WORK@/plugins/hello")

local function exists(path)
  local f = io.open(path)
  if f then
    f:close()
  end
  return f ~= nil
end

local sp = plugins.setup({ { src, name = "sparse", subdir = "lua/hello", main = "hello", opts = { word = "sparse" } } })
check("subdir loads the plugin", sp.sparse ~= nil and read("@WORK@/setup.out") == "sparse")
check("subdir checks out only that directory", not exists("@WORK@/plugins/sparse/lua/other/init.lua"))

plugins.ensure({ src, name = "sparse", subdir = "lua/other" })
check("another subdir adds its directory", exists("@WORK@/plugins/sparse/lua/other/init.lua"))
check("another subdir keeps the first one", exists("@WORK@/plugins/sparse/lua/hello/init.lua"))

plugins.ensure({ src, name = "sparse2", subdir = "lua/hello", rev = "@SECOND@" })
check("subdir with rev checks out rev", read("@WORK@/plugins/sparse2/.git/HEAD"):match("^@SECOND@") ~= nil)
check("subdir with rev has the plugin files", exists("@WORK@/plugins/sparse2/lua/hello/init.lua"))

plugins.ensure({ src, name = "sparse3", subdir = "lua/hello" })
plugins.ensure({ src, name = "sparse3" })
check("spec without subdir checks out the whole repo", exists("@WORK@/plugins/sparse3/lua/other/init.lua"))

plugins.ensure({ src, name = "tagged", rev = "v1" })
check("rev accepts a tag", read("@WORK@/plugins/tagged/.git/HEAD"):match("^@FIRST@") ~= nil)
plugins.ensure({ src, name = "tagged", rev = "v2" })
check("rev accepts an annotated tag", read("@WORK@/plugins/tagged/.git/HEAD"):match("^@SECOND@") ~= nil)
check("remembers the applied rev", read("@WORK@/plugins/tagged/.git/rex_pack_rev"):match("^v2\n@SECOND@") ~= nil)

check("names the clone after the repository", plugins.ensure({ src, subdir = "lua/other" }) == "@WORK@/plugins/src")

local conflict = plugins.setup({
  { src, name = "conflict", rev = "v1" },
  { src, name = "conflict", rev = "v2" },
})
check(
  "the first rev wins for a shared clone",
  conflict.conflict ~= nil and read("@WORK@/plugins/conflict/.git/HEAD"):match("^@FIRST@") ~= nil
)

check(
  "release_url points at the GitHub release of the tag",
  plugins.release_url({ "o/r" }, "1.2.3", "f.tar.gz") == "https://github.com/o/r/releases/download/v1.2.3/f.tar.gz"
)
check(
  "release_url accepts a GitHub clone URL",
  plugins.release_url({ "https://github.com/o/r.git" }, "1.2.3", "f")
    == "https://github.com/o/r/releases/download/v1.2.3/f"
)
check("release_url is nil for other sources", plugins.release_url({ "file:///tmp/r" }, "1.2.3", "f") == nil)

plugins.bin_root = "@WORK@/bin"
rawset(plugins, "release_url", function(_, version, file)
  return "file://@WORK@/releases/v" .. version .. "/" .. file
end)

local installed = "@WORK@/bin/hello/1.2.3/hello"
plugins.setup({ { src, name = "binned", main = "hello", bin = "hello", opts = { word = "bin" } } })
check("bin downloads the release for the plugin's VERSION", exists(installed))
check("bin passes the binary path to setup", read("@WORK@/bin.out") == installed)
check("bin keeps the other opts", read("@WORK@/setup.out") == "bin")
check("bin installs an executable", rex.exec({ installed }).stdout == "1.2.3\n")
check("bin leaves no download directory behind", not exists("@WORK@/bin/hello/.download"))

check(
  "bin falls back to the newest installed version on a checksum mismatch",
  plugins.bin({ name = "tampered", bin = "hello" }, "@WORK@/tampered") == installed
)
check("bin does not install a file that fails the checksum", not exists("@WORK@/bin/hello/2.0.0"))
check(
  "bin falls back to the newest installed version when the download fails",
  plugins.bin({ name = "unreleased", bin = "hello" }, "@WORK@/unreleased") == installed
)
check(
  "bin prefers a local build in dir",
  plugins.bin({ name = "dev", dir = "@WORK@/dev", bin = "hello" }, "@WORK@/dev") == "@WORK@/dev/bin/hello"
)
check("bin ignores a local build outside dir", plugins.bin({ name = "dev", bin = "hello" }, "@WORK@/dev") == installed)
check(
  "bin installs a new version",
  plugins.bin({ name = "upgraded", bin = "hello" }, "@WORK@/upgraded") == "@WORK@/bin/hello/1.10.0/hello"
)
check("bin removes the old versions after an install", not exists("@WORK@/bin/hello/1.2.3"))
rex.exec({ "rm", "-rf", "@WORK@/bin" })
check(
  "bin returns nil without raising when VERSION is missing",
  plugins.bin({ name = "unversioned", bin = "hello" }, "@WORK@/unversioned") == nil
)

if failures > 0 then
  error(failures .. " test(s) failed")
end
