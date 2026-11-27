return function(directory, process_directory)
  local register_toggle = require("git.terminal-toggle")(process_directory)
  require("git.rexdiff")(directory, register_toggle)
  require("git.lazygit")(register_toggle)
end
