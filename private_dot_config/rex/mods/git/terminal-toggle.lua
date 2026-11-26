return function(process_directory)
  return function(tool)
    local function tool_panes(ctx)
      local view, err = rex.call("session.view", { session_id = ctx.session_id })
      if not view then error(tool.label .. ": " .. tostring(err), 0) end
      for _, window in ipairs(view.windows or {}) do
        local contains_source = false
        local panes = {}
        for _, layer in ipairs(window.layers or {}) do
          for _, block in ipairs(layer.blocks or {}) do
            if block.block_id == ctx.block_id then contains_source = true end
            if block.label == tool.label and block.creator_name == "com.superlogical.terminal" then
              panes[#panes + 1] = block.block_id
            end
          end
        end
        if contains_source then return panes end
      end
      error(tool.label .. ": could not find the pane's tab", 0)
    end

    local function close_panes(ctx, panes)
      for _, block_id in ipairs(panes) do
        local result, err = rex.call("block.close", {
          session_id = ctx.session_id,
          block_id = block_id,
        })
        if not result then error(tool.label .. ": " .. tostring(err), 0) end
      end
      return true
    end

    local function pane_dir(block_id)
      local terminal = "com.superlogical.terminal"
      local process = rex.block.call(terminal, "process", { block_id = block_id })
      local foreground = process and process.foreground
      local cwd = process_directory(foreground)
      if cwd and cwd ~= "" then return cwd end
      local result = rex.block.call(terminal, "pwd", { block_id = block_id })
      return result and result.pwd
    end

    local function require_git_worktree(cwd)
      local result, err = rex.exec({ "git", "rev-parse", "--is-inside-work-tree" }, {
        cwd = cwd,
        timeout = 5,
        env = { GIT_DIR = false, GIT_WORK_TREE = false, GIT_COMMON_DIR = false },
      })
      if not result then error(tool.label .. ": could not check the Git repository: " .. tostring(err), 0) end
      if result.timed_out then error(tool.label .. ": checking the Git repository timed out", 0) end
      if not result.ok or not (result.stdout or ""):match("^true%s*$") then
        error(tool.label .. ": No Git working tree found in " .. cwd .. ". Open a folder inside a Git repository and try again.", 0)
      end
    end

    local function open_pane(ctx)
      local cwd = pane_dir(ctx.block_id)
      if not cwd or cwd == "" then
        error(tool.label .. ": could not determine the pane's working directory", 0)
      end
      require_git_worktree(cwd)
      local result, err = rex.call("session.new_split", {
        session_id = ctx.session_id,
        anchor_id = ctx.block_id,
        direction = "horizontal",
        side = "after",
        ratio = 0.55,
        focus = false,
        layout = { block = {
          flavor = "com.superlogical.terminal.shell",
          label = tool.label,
          options = { cwd = cwd, command = tool.command },
        } },
      })
      if not result then error(tool.label .. ": " .. tostring(err), 0) end
      return result
    end

    local toggle = { closed = open_pane, open = close_panes }
    rex.action{
      name = tool.action,
      title = tool.title,
      description = tool.description,
      category = "Git",
      keywords = tool.keywords,
      run = function(ctx)
        if not ctx.block_id then return end
        local panes = tool_panes(ctx)
        local state = #panes == 0 and "closed" or "open"
        return toggle[state](ctx, panes)
      end,
    }
    rex.bind(tool.shortcut, tool.action)
  end
end
