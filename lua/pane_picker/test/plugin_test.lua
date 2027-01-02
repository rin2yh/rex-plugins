local actions = {}
local declared
local layer
rawset(rex, "action", function(spec)
  actions[spec.name] = spec
end)
rawset(rex, "call", function(_, _)
  return { sessions = {} }
end)
rawset(rex, "session", {
  new_layer = function(spec)
    layer = spec.layout.block
    return { block_ids = { "picker" } }
  end,
})

local function open(opts, with_plugins)
  declared = nil
  layer = nil
  rawset(rex, "plugin", with_plugins and function(spec)
    declared = spec
  end or nil)
  local plugin = dofile(rex.args.dir .. "/init.lua")
  plugin.setup(opts)
  actions.pane_picker.run({ block_id = "block", session_id = "session", client_id = "client" })
  return assert(layer, "pane_picker did not open a layer")
end

do
  local block = open({ bin = "/opt/pane_picker", keys = { esc = "quit", j = false } }, true)
  assert(declared, "setup did not declare the plugin")
  assert(declared.name == "pane_picker", "the plugin is named " .. tostring(declared.name))
  assert(#declared.command == 1 and declared.command[1] == "/opt/pane_picker", "the command is not the binary")
  assert(declared.settings.keys.esc == "quit", "the settings lack the user's key")
  assert(declared.settings.keys.j == false, "the settings keep a removed key")
  assert(declared.settings.keys.k == "up", "the settings lack a default key")
  assert(block.flavor == "com.github.rin2yh.pane-picker.panes", "the layer opens " .. tostring(block.flavor))
  assert(block.options.client_id == "client", "the block does not get the client")
end

do
  local block = open({ keys = { esc = "quit" } }, true)
  assert(not declared, "setup declared the plugin without a binary")
  assert(
    block.flavor == "com.superlogical.terminal.shell",
    "without a binary the layer opens " .. tostring(block.flavor)
  )
end

do
  local block = open({ bin = "/opt/pane_picker" }, false)
  assert(
    block.flavor == "com.superlogical.terminal.shell",
    "without rex.plugin the layer opens " .. tostring(block.flavor)
  )
  assert(block.options.env.REX_PANE_CLIENT == "client", "the fzf picker does not get the client")
end

do
  declared = nil
  rawset(rex, "plugin", function(spec)
    declared = spec
  end)
  local plugin = dofile(rex.args.dir .. "/init.lua")
  plugin.setup({ bin = "/opt/pane_picker", keys = { g = "down" } })
  local ok = pcall(actions.pane_picker.run, { block_id = "block", session_id = "session", client_id = "client" })
  assert(ok, "a single g that replaces gg was rejected")
  plugin = dofile(rex.args.dir .. "/init.lua")
  plugin.setup({ bin = "/opt/pane_picker", keys = { x = "jump" } })
  ok = pcall(actions.pane_picker.run, { block_id = "block", session_id = "session", client_id = "client" })
  assert(not ok, "an unknown action was accepted")
end
