local config = {
  command = "claude",
}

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
  local running = process and (process.foreground or (process.ancestors and process.ancestors[1]))
  return running and running.cwd
end

local function show(ctx, window_id)
  local command =
    string.format("rex -C %s do session.select session_id=%s window_id=%s", ctx.client_id, ctx.session_id, window_id)
  local started, err = rex.exec.start(
    { os.getenv("SHELL") or "/bin/sh", "-lc", command },
    { detach = true, stdout = false, stderr = false }
  )
  if not started then
    rex.log("warn", "claude_tab: cannot show the new tab: " .. tostring(err))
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
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          options = {
            cwd = working_directory(ctx),
            initial_input = config.command .. "\n",
          },
        },
      },
    })
    if not tab then
      error(err)
    end
    if ctx.client_id then
      show(ctx, tab.window_id)
    end
  end,
})

local M = {}

function M.setup(opts)
  opts = opts or {}
  config.command = opts.command or config.command
  if opts.open_key then
    rex.bind(opts.open_key, "claude_tab")
  end
end

return M
