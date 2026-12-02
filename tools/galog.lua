-- galog.lua: log gate array writes (port &7Fxx) with frame and beam position, frames S_A..S_B
local function env(n, d) local v = os.getenv(n); if v == nil or v == "" then return d end; return v end
local A, B = tonumber(env("S_A", "500")), tonumber(env("S_B", "503"))
local OUTF = env("S_LOG", "galog.txt")
local NK = manager.machine.natkeyboard
local SCR = manager.machine.screens[":screen"]
local CPU = manager.machine.devices[":maincpu"]
local IOS = CPU.spaces["io"]
local F, LOG = 0, {}
TAP = IOS:install_write_tap(0x0000, 0xFFFF, "ga", function(o, d, m)
  if F >= A and F <= B then
    local hi = (o >> 8) & 0xFF
    if hi == 0x7F then LOG[#LOG + 1] = string.format("F%d v%d h%d GA %02X", F, SCR:vpos(), SCR:hpos(), d & 0xFF)
    elseif hi == 0xBC or hi == 0xBD then LOG[#LOG + 1] = string.format("F%d v%d h%d CRTC %04X %02X", F, SCR:vpos(), SCR:hpos(), o, d & 0xFF) end
  end
  return d end)
TAP2 = IOS:install_read_tap(0x0000, 0xFFFF, "ppib", function(o, d, m)
  if F >= A and F <= B and ((o >> 8) & 0xFF) == 0xF5 then LOG[#LOG + 1] = string.format("F%d v%d h%d PPIB %02X", F, SCR:vpos(), SCR:hpos(), d & 0xFF) end
  return d end)
FN = emu.add_machine_frame_notifier(function()
  F = F + 1
  if F == 60 then NK:post_coded(env("S_RUN", 'RUN"TRIANGLE.GAM') .. '{ENTER}') end
  if F > B then
    local f = io.open(OUTF, "w"); f:write(table.concat(LOG, "\n") .. "\n"); f:close()
    manager.machine:exit()
  end
end)
