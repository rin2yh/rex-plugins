local actions = {}
local binds = {}
local bind_args = {}
local session_id
local focus
local block_options
local process
local new_window_error
local split_params
local new_split_error
local selected
local detached
local shell
local shell_flag
local login_shell = "/bin/zsh"
local exec_error
local logged

rawset(os, "getenv", function(name)
  return name == "SHELL" and login_shell or nil
end)
rawset(rex, "action", function(spec)
  actions[spec.name] = spec
end)
rawset(rex, "bind", function(key, action, args)
  binds[key] = action
  bind_args[key] = args
end)
rawset(rex, "call", function(method, params)
  assert(method == "block.method" and params.method == "process", "unexpected call " .. method)
  assert(params.session_id == "s" and params.block_id == "b", "unexpected block")
  if not process then
    return nil, "no such method"
  end
  return process
end)
rawset(rex, "session", {
  new_window = function(params)
    if new_window_error then
      return nil, new_window_error
    end
    session_id = params.session_id
    focus = params.focus
    block_options = params.layout.block.options
    return { window_id = "w", block_ids = { "n" } }
  end,
  new_split = function(params)
    if new_split_error then
      return nil, new_split_error
    end
    split_params = params
    return { block_ids = { "n" } }
  end,
})

rawset(rex, "exec", {
  start = function(command, opts)
    if exec_error then
      return nil, exec_error
    end
    shell = command[1]
    shell_flag = command[2]
    selected = command[3]
    detached = opts.detach
    return {}
  end,
})
rawset(rex, "log", function(_, message)
  logged = message
end)

local plugin = dofile(rex.args.dir .. "/init.lua")

local function check(name, actual, expected)
  if actual ~= expected then
    error(string.format("FAIL: %s\nExpected:\n%s\nActual:\n%s", name, tostring(expected), tostring(actual)), 0)
  end
end

local function open(block_id, client_id)
  actions.claude_tab.run({ session_id = "s", block_id = block_id, client_id = client_id })
  return block_options
end

local function split(block_id, args)
  actions.claude_split.run({ session_id = "s", block_id = block_id }, args)
  return split_params
end

local function setup_claude(app)
  plugin.setup({ apps = { claude = app } })
end

plugin.setup()
check("Register nothing without apps", next(actions), nil)

setup_claude({})
check("Bind nothing without a key", next(binds), nil)
check("Title the tab action after the app", actions.claude_tab.title, "New Claude Tab")
check("Title the split action after the app", actions.claude_split.title, "Split Pane with Claude")
check("Find the tab action by the app name", actions.claude_tab.keywords, "tab claude new")

setup_claude({ title = "Claude Code", keywords = "agent" })
check("Use a custom title", actions.claude_tab.title, "New Claude Code Tab")
check("Add custom keywords", actions.claude_split.keywords, "split pane claude new agent")

setup_claude({ tab_key = "cmd+i" })
check("Bind tab_key to claude_tab", binds["cmd+i"], "claude_tab")
check("Leave claude_split unbound without split_key", next(binds, "cmd+i"), nil)

setup_claude({ split_key = "cmd+shift+i" })
check("Bind split_key to claude_split", binds["cmd+shift+i"], "claude_split")
check("Split to the right without split_direction", bind_args["cmd+shift+i"].direction, "right")
setup_claude({ split_key = "cmd+shift+i", split_direction = "down" })
check("Bind split_key with split_direction", bind_args["cmd+shift+i"].direction, "down")

process = { foreground = { cwd = "/work" }, ancestors = { { cwd = "/other" } } }
local options = open("b")
check("Open the tab in the current session", session_id, "s")
check("Focus the new tab", focus, true)
check("Start in the directory of the focused pane", options.cwd, "/work")
check("Type claude into the shell", options.initial_input, "claude\n")
check("Start the usual shell", options.command, nil)

process = { ancestors = { { cwd = "/other" } } }
check("Use the parent process without a foreground process", open("b").cwd, "/other")

process = { foreground = { name = "top" }, ancestors = { { name = "sudo" }, { cwd = "/work" }, { cwd = "/other" } } }
check("Skip processes whose directory cannot be read", open("b").cwd, "/work")

process = { foreground = { name = "top" } }
check("Leave out the directory when no process has one", open("b").cwd, nil)

process = nil
check("Leave out the directory for a pane that is not a terminal", open("b").cwd, nil)
check("Leave out the directory without a focused pane", open(nil).cwd, nil)

setup_claude({ command = "claude --continue" })
check("Type a custom command", open("b").initial_input, "claude --continue\n")

check("Select nothing without a client", selected, nil)
open("b", "c")
check("Show the new tab in the client", selected, "rex -C c do session.select session_id=s window_id=w")
check("Run the user's shell", shell, "/bin/zsh")
check("Find rex through the login shell", shell_flag, "-lc")
check("Keep the command running after the action returns", detached, true)

for _, path in ipairs({ "/bin/tcsh", "/bin/csh" }) do
  login_shell = path
  open("b", "c")
  check("Leave out the login flag that " .. path .. " rejects", shell_flag, "-c")
end

exec_error = "not found"
open("b", "c")
check("Log why the new tab cannot be shown", logged, "launcher: cannot show the new tab: not found")

new_window_error = "session_not_found"
local ok, err = pcall(open, "b")
check("Fail when the tab cannot be opened", ok, false)
check("Report why the tab cannot be opened", tostring(err):match("session_not_found"), "session_not_found")

new_window_error = nil
process = { foreground = { cwd = "/work" } }
setup_claude({ command = "claude" })
local params = split("b")
check("Split in the current session", params.session_id, "s")
check("Split the focused pane", params.anchor_id, "b")
check("Focus the new pane", params.focus, true)
check("Start the split in the directory of the focused pane", params.layout.block.options.cwd, "/work")
check("Type claude into the split", params.layout.block.options.initial_input, "claude\n")
check("Let Rex choose the pane without a focused pane", split(nil).anchor_id, nil)

local function placement(args)
  local placed = split("b", args)
  return placed.direction .. " " .. placed.side
end

check("Split to the right by default", placement(), "horizontal after")
for direction, expected in pairs({
  right = "horizontal after",
  left = "horizontal before",
  down = "vertical after",
  up = "vertical before",
}) do
  check("Split in direction " .. direction, placement({ direction = direction }), expected)
end

ok = pcall(split, "b", { direction = "below" })
check("Reject an unknown direction argument", ok, false)
ok, err = pcall(setup_claude, { split_key = "cmd+shift+i", split_direction = "below" })
check("Reject an unknown split_direction", ok, false)
check("List the split directions", tostring(err):match("right, left, down, or up"), "right, left, down, or up")

actions = {}
plugin.setup({
  apps = {
    claude = { command = "claude --continue" },
    nvim = { tab_key = "cmd+e", split_key = "cmd+shift+e", split_direction = "down" },
  },
})
actions.nvim_tab.run({ session_id = "s", block_id = "b" })
check("Type the app name without a command", block_options.initial_input, "nvim\n")
actions.nvim_split.run({ session_id = "s", block_id = "b" })
check("Type the app name into the split", split_params.layout.block.options.initial_input, "nvim\n")
check("Keep the command of each app", open("b").initial_input, "claude --continue\n")
check("Bind tab_key to the app", binds["cmd+e"], "nvim_tab")
check("Bind split_key to the app", binds["cmd+shift+e"], "nvim_split")
check("Bind split_direction to the app", bind_args["cmd+shift+e"].direction, "down")

actions = {}
for _, name in ipairs({ "my app", "claude-code", "" }) do
  ok, err = pcall(plugin.setup, { apps = { claude = {}, [name] = {} } })
  check("Reject the app name '" .. name .. "'", ok, false)
  check(
    "Explain app names",
    tostring(err):match("letters, digits, and underscores"),
    "letters, digits, and underscores"
  )
end
check("Reject apps given as a list", pcall(plugin.setup, { apps = { { command = "nvim" } } }), false)
ok, err = pcall(plugin.setup, { apps = { claude = {}, nvim = "nvim ." } })
check("Reject app options given as a string", ok, false)
check("Explain app options", tostring(err):match("nvim must be a table"), "nvim must be a table")
for _, option in ipairs({ "command", "title", "keywords" }) do
  ok, err = pcall(plugin.setup, { apps = { claude = {}, nvim = { [option] = { "nvim" } } } })
  check("Reject a " .. option .. " given as a list", ok, false)
  check("Explain the type of " .. option, tostring(err):match(option .. " of nvim must"), option .. " of nvim must")
end
check("Register nothing when an app is invalid", next(actions), nil)

setup_claude({})
new_split_error = "conflict"
ok, err = pcall(split, "b")
check("Fail when the pane cannot be split", ok, false)
check("Report why the pane cannot be split", tostring(err):match("conflict"), "conflict")
