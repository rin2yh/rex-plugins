local LABEL = "Panes"
local picker_blocks = {}

local SCRIPT = debug.getinfo(1, "S").source:match("^@?(.*/)") .. "pane_picker.sh"

local config = {
  bounds = { 0.25, 0.15, 0.5, 0.6 },
  keys = {
    j = "down",
    k = "up",
    l = "next_session",
    h = "prev_session",
    space = "toggle",
    z = { a = "toggle", o = "open", c = "close", R = "open_all", M = "close_all" },
    enter = "select",
    ["/"] = "filter",
    q = "quit",
    r = "refresh",
  },
}

local CLEAR_PENDING = "change-ghost()"
local FOLD_OPS = { "toggle", "open", "close", "open_all", "close_all" }

local function hex(text)
  return (text:gsub(".", function(c)
    return string.format("%02x", c:byte())
  end))
end

local function dispatch(key)
  return string.format(
    [[%s:transform:printf %%s '%s+'; [ "$FZF_INPUT_STATE" = enabled ] && printenv PANE_PICKER_FILTER_%s || printenv PANE_PICKER_KEY_"$FZF_GHOST"%s || printf ignore]],
    key,
    CLEAR_PENDING,
    hex(key),
    hex(key)
  )
end

local function picker_command()
  local actions = {
    down = "down",
    up = "up",
    next_session = 'transform:bash "$REX_PANE_PICKER_DIR/refresh.sh" jump next',
    prev_session = 'transform:bash "$REX_PANE_PICKER_DIR/refresh.sh" jump prev',
    select = "accept",
    quit = "abort",
    refresh = 'transform:printf %s "$PANE_PICKER_REFRESH"',
  }
  for _, op in ipairs(FOLD_OPS) do
    actions[op] = 'transform:bash "$REX_PANE_PICKER_DIR/refresh.sh" ' .. op .. " {1} {5} {2} {4} {6}"
  end
  local own, seconds, footer_keys = {}, {}, {}
  local function use(name, label)
    if name ~= "filter" and not actions[name] then
      error("pane_picker: unknown action '" .. tostring(name) .. "' in keys", 0)
    end
    footer_keys[name] = footer_keys[name] or {}
    table.insert(footer_keys[name], label)
    return name
  end
  for key, value in pairs(config.keys) do
    if type(value) == "table" then
      own[key] = "change-ghost(" .. hex(key) .. ")"
      for second, name in pairs(value) do
        if name then
          seconds[second] = seconds[second] or {}
          seconds[second][key] = use(name, key .. second)
        end
      end
    elseif value then
      own[key] = use(value, key)
    end
  end
  local keys, filter_keys = { "enter", "esc" }, {}
  for key in pairs(own) do
    if key ~= "enter" and key ~= "esc" then
      table.insert(filter_keys, key)
    end
  end
  for key in pairs(seconds) do
    if not own[key] and key ~= "enter" and key ~= "esc" then
      table.insert(filter_keys, key)
    end
  end
  table.sort(filter_keys)
  for _, key in ipairs(filter_keys) do
    table.insert(keys, key)
  end
  local filter_bindings = table.concat(filter_keys, ",")
  local has_filter_keys = #filter_keys > 0
  actions.filter = "toggle-track+show-input" .. (has_filter_keys and "+unbind(" .. filter_bindings .. ")" or "")
  local function action(name)
    return actions[name] or name
  end
  local command = { "bash", SCRIPT }
  local env = {
    ["PANE_PICKER_FILTER_" .. hex("enter")] = "accept-non-empty",
    ["PANE_PICKER_FILTER_" .. hex("esc")] = "hide-input+toggle-track"
      .. (has_filter_keys and "+rebind(" .. filter_bindings .. ")" or ""),
  }
  for _, key in ipairs(keys) do
    if seconds[key] or key == "enter" or key == "esc" then
      table.insert(command, "--bind=" .. dispatch(key))
      env["PANE_PICKER_KEY_" .. hex(key)] = own[key] and action(own[key])
      for prefix, name in pairs(seconds[key] or {}) do
        env["PANE_PICKER_KEY_" .. hex(prefix .. key)] = action(name)
      end
    else
      table.insert(command, "--bind=" .. key .. ":" .. CLEAR_PENDING .. "+" .. action(own[key]))
    end
  end
  local footer, basic_footer = {}, {}
  local rows = {
    {
      { "Move", "down", "up" },
      { "Session", "next_session", "prev_session" },
      { "Toggle", "toggle" },
    },
    {
      { "Select", "select" },
      { "Filter", "filter" },
      { "Refresh", "refresh" },
      { "Quit", "quit" },
    },
  }
  for _, row in ipairs(rows) do
    local hints, basic_hints = {}, {}
    for _, spec in ipairs(row) do
      local hint_keys = {}
      for i = 2, #spec do
        table.sort(footer_keys[spec[i]] or {})
        for _, key in ipairs(footer_keys[spec[i]] or {}) do
          table.insert(hint_keys, key)
        end
      end
      if #hint_keys > 0 then
        local hint = spec[1] .. ": " .. table.concat(hint_keys, "/")
        table.insert(hints, hint)
        if spec[2] ~= "refresh" then
          table.insert(basic_hints, hint)
        end
      end
    end
    if #hints > 0 then
      table.insert(footer, table.concat(hints, " | "))
    end
    if #basic_hints > 0 then
      table.insert(basic_footer, table.concat(basic_hints, " | "))
    end
  end
  env.PANE_PICKER_FOOTER = table.concat(footer, "\n")
  env.PANE_PICKER_BASIC_FOOTER = table.concat(basic_footer, "\n")
  return command, env
end

local ESC = string.char(27)
local function color(code, text)
  return string.format("%s[%sm%s%s[0m", ESC, code, text, ESC)
end

local function list_sessions()
  local attached, err = rex.call("session.attach_all", { event_scope = "session" })
  if not attached then
    error(err)
  end
  return attached.sessions or {}
end

local function block_method(session_id, block_id, method)
  return rex.call("block.method", {
    session_id = session_id,
    block_id = block_id,
    method = method,
    args = {},
  })
end

local function describe_block(session_id, block)
  local pane = { id = block.block_id, title = block.label }
  if block.creator_name ~= "com.superlogical.terminal" then
    return pane
  end
  local s = block_method(session_id, block.block_id, "program_status")
  local r = s and s.records and s.records[1]
  local t = block_method(session_id, block.block_id, "title")
  local title = t and t.title ~= "" and t.title
  pane.state = r and r.state
  pane.detail = r and r.msg
  local fg
  if not (title and pane.detail) then
    local p = block_method(session_id, block.block_id, "process")
    fg = p and (p.foreground or (p.ancestors and p.ancestors[1]))
    if fg and fg.cwd and not pane.detail then
      pane.detail = fg.cwd:gsub("^" .. (p.home or "~"), "~")
    end
  end
  pane.title = title or (fg and fg.name) or pane.title
  return pane
end

rex.action({
  name = "pane_picker_lines",
  title = "List Panes for the Pane Picker",
  args = { collapsed = "string?", snapshot = "boolean?" },
  run = function(_, args)
    local snapshot = args and args.snapshot
    local collapsed = {}
    for id in ((args and not snapshot and args.collapsed) or ""):gmatch("%S+") do
      collapsed[id] = true
    end
    local lines = {}
    local function prefix(kind, session_id, window_id, block_id, fold_id)
      local identity = kind == "pane" and block_id or fold_id
      local fields = { kind, session_id, block_id, window_id, fold_id, identity, "" }
      return table.concat(fields, "\t")
    end
    local function header(row_prefix, style, indent, label, count, is_folded)
      local folded = color(style, indent .. "▸ " .. label .. color("2", " (" .. count .. ")"))
      if is_folded then
        return row_prefix .. folded
      end
      local expanded = color(style, indent .. "▾ " .. label)
      if snapshot then
        local escaped = folded:gsub("%%", "%%25"):gsub("\t", "%%09")
        row_prefix = row_prefix .. escaped .. "\t"
      end
      return row_prefix .. expanded
    end
    for _, s in ipairs(list_sessions()) do
      local view = rex.session.view({ session_id = s.session_id })
      local session_folded = collapsed[s.session_id]
      local session_line, session_prefix, tab_count = nil, nil, 0
      for wi, w in ipairs(view and view.windows or {}) do
        local blocks, focused_block = {}, nil
        for _, layer in ipairs(w.layers or {}) do
          for _, b in ipairs(layer.blocks or {}) do
            if not picker_blocks[b.block_id] then
              table.insert(blocks, b)
              if b.block_id == w.focused_block_id then
                focused_block = b
              end
            end
          end
        end
        focused_block = focused_block or blocks[1]
        if focused_block then
          tab_count = tab_count + 1
          if not session_line then
            session_line = #lines + 1
            session_prefix = prefix("session", s.session_id, w.window_id, focused_block.block_id, s.session_id)
            lines[session_line] = ""
          end
          if not session_folded then
            local tab_folded = collapsed[w.window_id]
            local panes, focused = {}, nil
            if not tab_folded then
              for _, b in ipairs(blocks) do
                local pane = describe_block(s.session_id, b)
                table.insert(panes, pane)
                if b == focused_block then
                  focused = pane
                end
              end
            end
            focused = focused or describe_block(s.session_id, focused_block)
            local name = w.label
            if not name or name:match("^Window %x+$") then
              name = focused.title
            end
            local label = string.format("%d. %s", wi, name)
            local row_prefix = prefix("tab", s.session_id, w.window_id, focused.id, w.window_id)
            lines[#lines + 1] = header(row_prefix, "1;34", "  ", label, #blocks .. " panes", tab_folded)
            for _, pane in ipairs(panes) do
              local text = "      " .. (pane.state and "★ " or "• ") .. pane.title
              if pane.state then
                text = text .. " " .. color(pane.state == "working" and "33" or "32", pane.state)
              end
              if pane.detail then
                text = text .. " " .. color("2", pane.detail)
              end
              local row_prefix = prefix("pane", s.session_id, w.window_id, pane.id, w.window_id)
              lines[#lines + 1] = row_prefix .. (snapshot and "\t" or "") .. text
            end
          end
        end
      end
      if session_line then
        local label = "■ " .. (s.label or "session")
        lines[session_line] = header(session_prefix, "1;35", "", label, tab_count .. " tabs", session_folded)
      end
    end
    return table.concat(lines, "\n")
  end,
})

rex.action({
  name = "pane_picker",
  title = "Toggle Pane Picker",
  keywords = "pane tab session claude agent sidebar",
  run = function(ctx)
    local here
    local closed = {}
    local missing = {}
    for block_id in pairs(picker_blocks) do
      missing[block_id] = true
    end
    for _, s in ipairs(list_sessions()) do
      local view = rex.session.view({ session_id = s.session_id })
      for _, w in ipairs(view and view.windows or {}) do
        for _, layer in ipairs(w.layers or {}) do
          for _, b in ipairs(layer.blocks or {}) do
            if b.block_id == ctx.block_id then
              here = w.window_id
            end
            local block_id = b.block_id
            if picker_blocks[block_id] then
              missing[block_id] = nil
              if rex.call("block.close", { session_id = s.session_id, block_id = block_id }) then
                picker_blocks[block_id] = nil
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
    for block_id in pairs(missing) do
      picker_blocks[block_id] = nil
    end
    if closed[here] then
      return
    end
    local command, env = picker_command()
    env.REX_PANE_CLIENT = ctx.client_id
    local picker, err = rex.session.new_layer({
      session_id = ctx.session_id,
      window_id = here,
      bounds = config.bounds,
      focus = true,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          label = LABEL,
          options = {
            command = command,
            env = env,
          },
        },
      },
    })
    if not picker then
      error(err)
    end
    picker_blocks[picker.block_ids[1]] = true
  end,
})

local M = {}

function M.setup(opts)
  opts = opts or {}
  config.bounds = opts.bounds or config.bounds
  for key, value in pairs(opts.keys or {}) do
    if type(value) == "table" and type(config.keys[key]) == "table" then
      for second, name in pairs(value) do
        config.keys[key][second] = name
      end
    else
      config.keys[key] = value
    end
  end
  if opts.open_key then
    rex.bind(opts.open_key, "pane_picker")
  end
end

return M
