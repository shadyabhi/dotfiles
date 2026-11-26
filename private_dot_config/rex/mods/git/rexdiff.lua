return function(directory, register_toggle)
  register_toggle{
    label = "revdiff",
    action = "rexdiff_show",
    shortcut = "ctrl+cmd+d",
    title = "revdiff: Toggle Changes",
    description = "Closes this tab's revdiff panes, or opens changes in the focused pane's agent worktree or process directory. Completed annotations are copied to the clipboard.",
    keywords = "git diff changes revdiff rexdiff untracked",
    command = { "/bin/sh", directory .. "/revdiff-clipboard.sh", "--untracked" },
  }
end
