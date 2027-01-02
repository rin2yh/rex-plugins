local CREATOR = "com.github.rin2yh.pane-picker-go"
local actions, binds, declared, layer, closed
local blocks = {}

rawset(rex, "action", function(spec)
  actions[spec.name] = spec
end)
rawset(rex, "bind", function(key, action)
  binds[key] = action
end)
rawset(rex, "call", function(method, params)
  if method == "session.attach_all" then
    return { sessions = { { session_id = "session" } } }
  end
  if method == "block.close" then
    table.insert(closed, params.block_id)
    return {}
  end
  error("unexpected call " .. method)
end)
rawset(rex, "session", {
  view = function()
    return { active_window_id = "window", windows = { { window_id = "window", layers = { { blocks = blocks } } } } }
  end,
  new_layer = function(spec)
    layer = spec
    return { block_ids = { "picker" } }
  end,
})

local function setup(opts, without_plugins)
  actions, binds, declared, layer, closed = {}, {}, nil, nil, {}
  rawset(rex, "plugin", not without_plugins and function(spec)
    declared = spec
  end or nil)
  return pcall(dofile(rex.args.dir .. "/init.lua").setup, opts)
end

local ctx = { block_id = "shell", session_id = "session", client_id = "client" }

do
  assert(setup({ bin = "/opt/pane_picker_go", open_key = "cmd+p" }))
  assert(declared.name == "pane_picker_go", "the plugin is named " .. tostring(declared.name))
  assert(#declared.command == 1 and declared.command[1] == "/opt/pane_picker_go", "the command is not the binary")
  assert(declared.settings.keys.gg == "first" and declared.settings.keys.q == "quit", "the default keys are missing")
  assert(binds["cmd+p"] == "pane_picker_go", "the open key is not bound")
  blocks = { { block_id = "shell", creator_name = "com.superlogical.terminal" } }
  actions.pane_picker_go.run(ctx)
  assert(layer, "the action did not open a layer")
  assert(layer.window_id == "window" and layer.session_id == "session", "the layer is in another window")
  assert(layer.layout.block.flavor == CREATOR .. ".panes", "the layer opens " .. tostring(layer.layout.block.flavor))
  assert(layer.layout.block.options.client_id == "client", "the block does not get the client")
  assert(layer.bounds[1] == 0.25, "the default bounds are missing")
end

do
  assert(setup({ bin = "/opt/pane_picker_go", bounds = { 0, 0, 1, 1 } }))
  blocks = {
    { block_id = "shell", creator_name = "com.superlogical.terminal" },
    { block_id = "open", creator_name = CREATOR },
  }
  actions.pane_picker_go.run(ctx)
  assert(#closed == 1 and closed[1] == "open", "the open picker was not closed")
  assert(not layer, "a second picker opened in the window where one was closed")
  blocks = { { block_id = "shell", creator_name = "com.superlogical.terminal" } }
  actions.pane_picker_go.run(ctx)
  assert(layer.bounds[3] == 1, "the bounds option is not used")
end

do
  assert(setup({ bin = "/opt/pane_picker_go", keys = { esc = "quit", j = false, g = "first", dd = "last" } }))
  local keys = declared.settings.keys
  assert(keys.esc == "quit" and keys.q == "quit", "a new key replaced the default for its action")
  assert(keys.j == nil, "a key set to false stays")
  assert(keys.g == "first" and keys.gg == nil, "g did not replace gg")
  assert(keys.dd == "last" and keys.G == "last", "dd replaced an unrelated key")
end

do
  local ok, err = setup({ bin = "/opt/pane_picker_go", keys = { x = "jump" } })
  assert(not ok and tostring(err):find("unknown action 'jump'", 1, true), "an unknown action was accepted")
  ok, err = setup({})
  assert(not ok and tostring(err):find("no binary", 1, true), "setup ran without a binary")
  assert(not declared, "the plugin was declared without a binary")
  ok, err = setup({ bin = "/opt/pane_picker_go" }, true)
  assert(not ok and tostring(err):find("block plugins", 1, true), "setup ran on a Rex without block plugins")
end
