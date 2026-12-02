-- prof.lua: time spent per stage (between marker addresses) in microseconds (= NOPs)
-- env S_MARKS "name=hexaddr,...", S_FROM, S_FRAMES, S_KEYS like run.lua, S_OUT file
local function env(n, d) local v = os.getenv(n); if v == nil or v == "" then return d end; return v end
local CPU = manager.machine.devices[":maincpu"]
local MEM = CPU.spaces["program"]
local NK = manager.machine.natkeyboard
local FROM, MAXF = tonumber(env("S_FROM", "500")), tonumber(env("S_FRAMES", "800"))
local KEYFIELD = {}
for row = 0, 9 do
  local port = manager.machine.ioport.ports[string.format(":kbrow.%d", row)]
  if port then for name, f in pairs(port.fields) do for bit = 0, 7 do if f.mask == (1 << bit) then KEYFIELD[row * 8 + bit] = f end end end end
end
local SCHED = {}
for a, b, k in env("S_KEYS", ""):gmatch("(%d+)-(%d+):(%d+)") do SCHED[#SCHED + 1] = { tonumber(a), tonumber(b), tonumber(k) } end
local POKES = {}
for fr, a, v in env("S_POKE", ""):gmatch("(%d+):(%x+)=(%d+)") do POKES[#POKES + 1] = { tonumber(fr), tonumber(a, 16), tonumber(v) } end
local marks, names = {}, {}
for n, a in env("S_MARKS", ""):gmatch("([%w_%.]+)=(%x+)") do marks[tonumber(a, 16)] = n; names[#names + 1] = n end
local acc, cur, t0 = {}, nil, nil
local F = 0
TAPS = {}
for a, n in pairs(marks) do
  TAPS[#TAPS + 1] = MEM:install_read_tap(a, a, "m" .. n, function(o, d, m)
    if F >= FROM and CPU.state["PC"].value == o then
      local t = manager.machine.time:as_double()
      if cur then acc[cur] = (acc[cur] or 0) + (t - t0) end
      cur, t0 = n, t
    end
    return d end)
end
FN = emu.add_machine_frame_notifier(function()
  F = F + 1
  if F == 60 then NK:post_coded(env("S_RUN", 'RUN"TRIANGLE.GAM') .. '{ENTER}') end
  for _, s in ipairs(SCHED) do local f = KEYFIELD[s[3]]; if f then if F == s[1] then f:set_value(1) elseif F == s[2] then f:set_value(0) end end end
  for _, p in ipairs(POKES) do if F == p[1] then MEM:write_u8(p[2], p[3]) end end
  if F >= MAXF then
    local tot = 0
    for _, n in ipairs(names) do tot = tot + (acc[n] or 0) end
    local f = io.open(env("S_OUT", "prof.txt"), "w")
    for _, n in ipairs(names) do
      f:write(string.format("%-14s %8.0f us/frame-of-50Hz %5.1f%%\n", n, (acc[n] or 0) * 1e6 / (MAXF - FROM), 100 * (acc[n] or 0) / tot))
    end
    f:close()
    manager.machine:exit()
  end
end)
