local config = {
  command = "claude",
}

local splits = {
  right = { direction = "horizontal", side = "after" },
  left = { direction = "horizontal", side = "before" },
  down = { direction = "vertical", side = "after" },
  up = { direction = "vertical", side = "before" },
}

local function placement(direction)
  return splits[direction] or error("claude_launcher: the split direction must be right, left, down, or up")
end

local function working_directory(ctx)
  if not ctx.block_id then
    return nil
  end
  local process = rex.call("block.method", {
    session_id = ctx.session_id,
    block_id = ctx.block_id,
    method = "process",
    args = {},
  })
  if not process then
    return nil
  end
  if process.foreground and process.foreground.cwd then
    return process.foreground.cwd
  end
  for _, ancestor in ipairs(process.ancestors or {}) do
    if ancestor.cwd then
      return ancestor.cwd
    end
  end
  return nil
end

local function claude_layout(ctx)
  return {
    block = {
      flavor = "com.superlogical.terminal.shell",
      options = {
        cwd = working_directory(ctx),
        initial_input = config.command .. "\n",
      },
    },
  }
end

local function show(ctx, window_id)
  local command =
    string.format("rex -C %s do session.select session_id=%s window_id=%s", ctx.client_id, ctx.session_id, window_id)
  local shell = os.getenv("SHELL") or "/bin/sh"
  local flags = shell:match("/t?csh$") and "-c" or "-lc"
  local started, err = rex.exec.start({ shell, flags, command }, { detach = true, stdout = false, stderr = false })
  if not started then
    rex.log("warn", "claude_launcher: cannot show the new tab: " .. tostring(err))
  end
end

rex.action({
  name = "claude_tab",
  title = "New Claude Tab",
  keywords = "tab claude agent new",
  run = function(ctx)
    local tab, err = rex.session.new_window({
      session_id = ctx.session_id,
      focus = true,
      layout = claude_layout(ctx),
    })
    if not tab then
      error(err)
    end
    if ctx.client_id then
      show(ctx, tab.window_id)
    end
  end,
})

rex.action({
  name = "claude_split",
  title = "Split Pane with Claude",
  keywords = "split pane claude agent new",
  args = { direction = "string?" },
  run = function(ctx, args)
    local split = placement(args and args.direction or "right")
    local pane, err = rex.session.new_split({
      session_id = ctx.session_id,
      anchor_id = ctx.block_id,
      direction = split.direction,
      side = split.side,
      focus = true,
      layout = claude_layout(ctx),
    })
    if not pane then
      error(err)
    end
  end,
})

local M = {}

function M.setup(opts)
  opts = opts or {}
  config.command = opts.command or config.command
  if opts.tab_key then
    rex.bind(opts.tab_key, "claude_tab")
  end
  if opts.split_key then
    local direction = opts.split_direction or "right"
    placement(direction)
    rex.bind(opts.split_key, "claude_split", { direction = direction })
  end
end

return M
