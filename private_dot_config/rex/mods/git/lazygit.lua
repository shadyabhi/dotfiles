return function(register_toggle)
  register_toggle{
    label = "lazygit",
    action = "lazygit_toggle",
    shortcut = "ctrl+cmd+g",
    title = "lazygit: Toggle Git",
    description = "Closes this tab's lazygit panes, or opens lazygit in the focused pane's agent worktree or process directory.",
    keywords = "git lazygit status commit branch",
    command = { "lazygit" },
  }
end
