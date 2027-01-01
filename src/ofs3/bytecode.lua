-- One cache per installed script. Ethos shares globals across scripts, so
-- only modules loaded here inherit this loader. Keep their other globals.
local base = ...
local native = loadfile
local env = setmetatable({}, {__index = _ENV, __newindex = _ENV})
local pending
local nextAt = 0

-- Sortable timestamp, not elapsed seconds. Ignore missing and empty files.
local function stamp(path)
  local ok, st = pcall(os.stat, path)
  local t = ok and type(st) == "table" and st.size and st.size > 0 and st.mtime
  if type(t) == "table" then
    local day = (t.year * 12 + t.month) * 31 + t.day
    return ((day * 24 + t.hour) * 60 + t.minute) * 60 + t.second
  end
end

local function loadModule(path, mode, scope)
  if type(path) ~= "string" or not path:match("%.lua$") or path:find("..", 1, true)
      or (path:find(":", 1, true) and path:sub(1, #base) ~= base)
      or path:sub(1, 1) == "/" or (scope and scope ~= _ENV and scope ~= env) then
    if scope then return native(path, mode, scope) end
    return native(path, mode)
  end
  local source = path:sub(1, #base) == base and path or base .. path
  local modified = stamp(source)
  if modified then
    local compiled = source .. "c"
    local saved = stamp(compiled)
    if saved and saved >= modified then
      local ok, chunk = pcall(native, compiled, "b", env)
      if ok and chunk then return chunk end
    end
  end
  local chunk, err = native(source, mode or "t", env)
  if chunk and modified then
    pending = pending or {}
    pending[source] = true
  end
  return chunk, err
end
rawset(env, "loadfile", loadModule)

-- Remove before compiling. A write failure must not cause a busy retry.
local function step()
  if not pending then return end
  local now = os.clock()
  if now < nextAt then return end
  nextAt = now + 0.1
  local source = next(pending)
  pending[source] = nil
  if not next(pending) then pending = nil end
  pcall(system.compile, source, false)
end

return loadModule, step
