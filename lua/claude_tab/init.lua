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
      rex.client.queue("session.select", { session_id = ctx.session_id, window_id = tab.window_id })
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
