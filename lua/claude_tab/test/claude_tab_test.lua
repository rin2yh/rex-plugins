local actions = {}
local binds = {}
local session_id
local focus
local block_options
local process
local new_window_error
local selected
local detached
local shell_flag
local exec_error
local logged

rawset(rex, "action", function(spec)
  actions[spec.name] = spec
end)
rawset(rex, "bind", function(key, action)
  binds[key] = action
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
})

rawset(rex, "exec", {
  start = function(command, opts)
    if exec_error then
      return nil, exec_error
    end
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

local function open(block_id)
  actions.claude_tab.run({ session_id = "s", block_id = block_id })
  return block_options
end

plugin.setup()
check("Bind nothing without open_key", next(binds), nil)

plugin.setup({ open_key = "cmd+i" })
check("Bind open_key to claude_tab", binds["cmd+i"], "claude_tab")

process = { foreground = { cwd = "/work" }, ancestors = { { cwd = "/other" } } }
local options = open("b")
check("Open the tab in the current session", session_id, "s")
check("Focus the new tab", focus, true)
check("Start in the directory of the focused pane", options.cwd, "/work")
check("Type claude into the shell", options.initial_input, "claude\n")
check("Start the usual shell", options.command, nil)

process = { ancestors = { { cwd = "/other" } } }
check("Use the parent process without a foreground process", open("b").cwd, "/other")

process = nil
check("Leave out the directory for a pane that is not a terminal", open("b").cwd, nil)
check("Leave out the directory without a focused pane", open(nil).cwd, nil)

plugin.setup({ command = "claude --continue" })
check("Type a custom command", open("b").initial_input, "claude --continue\n")

check("Select nothing without a client", selected, nil)
actions.claude_tab.run({ session_id = "s", block_id = "b", client_id = "c" })
check("Show the new tab in the client", selected, "rex -C c do session.select session_id=s window_id=w")
check("Find rex through the login shell", shell_flag, "-lc")
check("Keep the command running after the action returns", detached, true)

exec_error = "not found"
actions.claude_tab.run({ session_id = "s", block_id = "b", client_id = "c" })
check("Log why the new tab cannot be shown", logged, "claude_tab: cannot show the new tab: not found")

new_window_error = "session_not_found"
local ok, err = pcall(open, "b")
check("Fail when the tab cannot be opened", ok, false)
check("Report why the tab cannot be opened", tostring(err):match("session_not_found"), "session_not_found")
