local LABEL = "Panes"
local CREATOR = "com.github.rin2yh.pane-picker-go"
local FLAVOR = CREATOR .. ".panes"

local ACTIONS = {
  down = true,
  up = true,
  first = true,
  last = true,
  next_session = true,
  prev_session = true,
  toggle = true,
  open_all = true,
  close_all = true,
  select = true,
  filter = true,
  quit = true,
  refresh = true,
  help = true,
}

local function defaults()
  return {
    bounds = { 0.25, 0.15, 0.5, 0.6 },
    keys = {
      j = "down",
      k = "up",
      gg = "first",
      G = "last",
      l = "next_session",
      h = "prev_session",
      space = "toggle",
      R = "open_all",
      M = "close_all",
      enter = "select",
      ["/"] = "filter",
      q = "quit",
      r = "refresh",
      ["?"] = "help",
    },
  }
end

local function first_press(key)
  return key:match("^(%S)%1$") or key
end

local function merge_keys(keys, user)
  for key, action in pairs(user) do
    if action then
      if not ACTIONS[action] then
        error("pane_picker_go: unknown action '" .. tostring(action) .. "' in keys", 0)
      end
      for default in pairs(keys) do
        if user[default] == nil and first_press(default) == first_press(key) then
          keys[default] = nil
        end
      end
    end
    keys[key] = action or nil
  end
  return keys
end

local function toggle(ctx, bounds)
  local attached, err = rex.call("session.attach_all", { event_scope = "session" })
  if not attached then
    error(err)
  end
  local here
  local closed = {}
  for _, s in ipairs(attached.sessions or {}) do
    local view = rex.session.view({ session_id = s.session_id })
    for _, w in ipairs(view and view.windows or {}) do
      for _, layer in ipairs(w.layers or {}) do
        for _, b in ipairs(layer.blocks or {}) do
          if b.block_id == ctx.block_id then
            here = w.window_id
          end
          if b.creator_name == CREATOR then
            if rex.call("block.close", { session_id = s.session_id, block_id = b.block_id }) then
              closed[w.window_id] = true
            end
          end
        end
      end
    end
    if s.session_id == ctx.session_id and not here then
      here = view and view.active_window_id
    end
  end
  if closed[here] then
    return
  end
  local picker, layer_err = rex.session.new_layer({
    session_id = ctx.session_id,
    window_id = here,
    bounds = bounds,
    focus = true,
    layout = { block = { flavor = FLAVOR, label = LABEL, options = { client_id = ctx.client_id } } },
  })
  if not picker then
    error(layer_err)
  end
end

local M = {}

function M.setup(opts)
  opts = opts or {}
  if not rex.plugin then
    error("pane_picker_go: this Rex runs no block plugins. It needs Rex 1.1 or newer.", 0)
  end
  if not opts.bin then
    error("pane_picker_go: no binary. Set bin = 'pane_picker_go' on the spec.", 0)
  end
  local config = defaults()
  config.bounds = opts.bounds or config.bounds
  merge_keys(config.keys, opts.keys or {})
  rex.plugin({ name = "pane_picker_go", command = { opts.bin }, settings = { keys = config.keys } })
  rex.action({
    name = "pane_picker_go",
    title = "Toggle Pane Picker (Go)",
    keywords = "pane tab session claude agent sidebar",
    run = function(ctx)
      toggle(ctx, config.bounds)
    end,
  })
  if opts.open_key then
    rex.bind(opts.open_key, "pane_picker_go")
  end
end

return M
