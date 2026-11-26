return function(directory, process_directory)

  local function review_panes(ctx)
    local view, err = rex.call("session.view", { session_id = ctx.session_id })
    if not view then error("revdiff: " .. tostring(err), 0) end
    for _, window in ipairs(view.windows or {}) do
      local contains_source = false
      local reviews = {}
      for _, layer in ipairs(window.layers or {}) do
        for _, block in ipairs(layer.blocks or {}) do
          if block.block_id == ctx.block_id then contains_source = true end
          if block.label == "revdiff" and block.creator_name == "com.superlogical.terminal" then
            reviews[#reviews + 1] = block.block_id
          end
        end
      end
      if contains_source then return reviews end
    end
    error("revdiff: could not find the pane's tab", 0)
  end

  local function close_reviews(ctx, reviews)
    for _, block_id in ipairs(reviews) do
      local result, err = rex.call("block.close", {
        session_id = ctx.session_id,
        block_id = block_id,
      })
      if not result then error("revdiff: " .. tostring(err), 0) end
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
    if not result then error("revdiff: could not check the Git repository: " .. tostring(err), 0) end
    if result.timed_out then error("revdiff: checking the Git repository timed out", 0) end
    if not result.ok or not result.stdout:match("^true%s*$") then
      error("revdiff: No Git working tree found in " .. cwd .. ". Open a folder inside a Git repository and try again.", 0)
    end
  end

  rex.action{
    name = "rexdiff_show",
    title = "revdiff: Toggle Changes",
    description = "Closes this tab's revdiff panes, or opens changes in the focused pane's agent worktree or process directory. Completed annotations are copied to the clipboard.",
    category = "Git",
    keywords = "git diff changes revdiff rexdiff untracked",
    run = function(ctx)
      if not ctx.block_id then return end
      local reviews = review_panes(ctx)
      if #reviews > 0 then return close_reviews(ctx, reviews) end
      local cwd = pane_dir(ctx.block_id)
      if not cwd or cwd == "" then
        error("revdiff: could not determine the pane's working directory", 0)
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
          label = "revdiff",
          options = { cwd = cwd, command = { "/bin/sh", directory .. "/revdiff-clipboard.sh", "--untracked" } },
        } },
      })
      if not result then error("revdiff: " .. tostring(err), 0) end
      return result
    end,
  }

  rex.bind("ctrl+cmd+d", "rexdiff_show")
end
