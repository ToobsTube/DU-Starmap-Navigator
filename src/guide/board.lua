-- NAVIGATOR SETUP GUIDE - board. Link one or more screens to any slot.
-- It only hands the guide to the screens; the screen does the rest by itself.
local guide=__GUIDE__
local function isScreen(s)
  for _,fn in ipairs({"getClass","getElementClass"}) do
    local ok,c=pcall(function() return s[fn]() end)
    if ok and type(c)=="string" then return c:lower():find("screen")~=nil end
  end
  return (pcall(function() return s.getScriptOutput() end))
end
local n=0
for _,s in pairs({slot1 or false,slot2 or false,slot3 or false,slot4 or false,slot5 or false,
                  slot6 or false,slot7 or false,slot8 or false,slot9 or false,slot10 or false}) do
  if s and isScreen(s) then
    s.activate()
    s.setRenderScript(guide)
    n=n+1
  end
end
if n==0 then system.print("[GUIDE] No screen found - link a screen to this board, then turn it on again")
else system.print("[GUIDE] Navigator Setup Guide is on "..n..(n==1 and " screen" or " screens").." - click NEXT on the screen to start") end
