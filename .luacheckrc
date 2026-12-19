-- luacheck rules for tools/check.sh (luacheck stage). Run: luacheck .
-- The browser build is PUC Lua 5.1 (love.js), so the standard is lua51:
-- a LuaJIT-only global (bit, jit, table.new) is reported as undefined.
std = "lua51"
globals = { "love" }
exclude_files = { "libs/**", "Tower Defense assets/**", "build/**", "dist/**" }

-- Only the global-variable warnings (1xx) for now: setting, mutating or
-- reading a global that is not declared above. That class is how a local
-- function called before its definition shows up, and it crashes at run
-- time. Unused variables, shadowing and whitespace (about 380 warnings,
-- none a crash) can be turned on later by widening this list.
only = { "1" }
