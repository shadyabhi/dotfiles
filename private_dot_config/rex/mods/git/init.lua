return function(directory, process_directory)
  local register_toggle = dofile(directory .. "/terminal-toggle.lua")(process_directory)
  dofile(directory .. "/rexdiff.lua")(directory, register_toggle)
  dofile(directory .. "/lazygit.lua")(register_toggle)
end
