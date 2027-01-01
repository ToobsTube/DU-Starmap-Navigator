-- ================================================================
-- NAVIGATOR SHIP - SCREEN VERSION v2.4.0
-- Dual Universe Navigation System
--
-- SLOT CONNECTIONS: link to ANY slot, in any order — auto-detected at startup.
--   Required: Screen Unit, Databank, Receiver, Emitter
--   Optional: a 2nd Databank (flight-script navdatabank: Arch, Saga, Helmsman)
-- Check the Lua console after activating for a "[NAV] slot1=... slot2=..." line
-- confirming what was detected as what.
--
-- Mouse-driven UI. Chat commands for editing selected items.
-- Tabs: Personal | per org (learned from sync)
-- Left panel: Waypoints   Middle: Routes / Stops   Right: Nav + Actions
-- ================================================================

--[[@
slot=-5
event=onStart()
args=
]]
function FormatDist(m)
  if not m then return "---" end
  if m>=2e7  then return string.format("%.2f su",m/200000)
  elseif m>=1e6  then return string.format("%.1f Mm",m/1e6)
  elseif m>=1000 then return string.format("%.1f km",m/1000)
  else return string.format("%.0f m",m) end
end
function FormatTime(s)
  if not s or s<0 then return "---" end
  if s>=86400 then
    local d=math.floor(s/86400); local h=math.floor((s%86400)/3600)
    return string.format("%dd %dh",d,h)
  elseif s>=3600 then
    local h=math.floor(s/3600); local m=math.floor((s%3600)/60)
    return string.format("%dh %02dm",h,m)
  else
    local m=math.floor(s/60); local sc=math.floor(s%60)
    return string.format("%dm %02ds",m,sc)
  end
end
-- CalcSpeed=0 (default) auto-detects the ship's real max speed via
-- construct.getMaxSpeed() (already in m/s, no conversion needed). Set
-- CalcSpeed to a specific km/h value to plan at a slower cruise speed
-- instead — e.g. to save fuel, or to see how long a trip takes if you're
-- running low and can't push max speed.
function GetCruiseSpeedMS()
  if CalcSpeed and CalcSpeed>0 then return CalcSpeed/3.6,false end
  local ok,v=pcall(function() return construct.getMaxSpeed() end)
  if ok and v and v>0 then return v,true end
  return 30000/3.6,false
end
function CalcTravelTime(dist)
  if not dist or dist<=0 then return nil end
  local V=GetCruiseSpeedMS()
  local mass=construct and construct.getMass() or 0
  local Aa=CalcThrust and mass>0 and (CalcThrust*1000/mass) or (CalcAccel or 5)
  local brakeN=construct and construct.getMaxBrake and construct.getMaxBrake() or 0
  local Ad=CalcBrake and CalcBrake>0 and (CalcBrake*1000/math.max(mass,1))
         or (brakeN>0 and mass>0 and brakeN/mass)
         or Aa  -- fallback: symmetric (same as turn-and-burn)
  if Aa<=0 then return dist/math.max(V,1) end
  local d_accel=V*V/(2*Aa)
  local d_decel=V*V/(2*Ad)
  if d_accel+d_decel>=dist then
    -- triangle profile — find peak speed given asymmetric arms
    local Vp=math.sqrt(2*dist/(1/Aa+1/Ad))
    return Vp/Aa+Vp/Ad
  else
    return V/Aa+V/Ad+(dist-d_accel-d_decel)/V
  end
end
function ParsePos(s)
  if not s or s=="" then return nil end
  local w,b,x,y,z=s:match("::pos{(%d+),(%d+),([-%.%d]+),([-%.%d]+),([-%.%d]+)}")
  if not x then return nil end
  w,b,x,y,z=tonumber(w),tonumber(b),tonumber(x),tonumber(y),tonumber(z)
  if b==0 then return {x=x,y=y,z=z} end
  if Atlas then
    local sys=Atlas[0] or Atlas[1]
    if type(sys)=="table" then
      for _,body in pairs(sys) do
        if type(body)=="table" and body.id==b then
          local c=type(body.center)=="table" and body.center or nil
          if c and c[1] then
            local deg=math.pi/180
            local lat,lon,alt=x*deg,y*deg,z
            local r=(body.radius or 0)+alt
            local cx=r*math.cos(lat)*math.cos(lon)
            local cy=r*math.cos(lat)*math.sin(lon)
            local cz=r*math.sin(lat)
            return {x=c[1]+cx,y=c[2]+cy,z=c[3]+cz}
          end
        end
      end
    end
  end
  return nil
end
function CalcDist(p1,p2)
  if not p1 or not p2 then return nil end
  local dx,dy,dz=p1.x-p2.x,p1.y-p2.y,p1.z-p2.z
  return math.sqrt(dx*dx+dy*dy+dz*dz)
end
-- Chat words that belong to Helmsman (seat flight script). Every running script
-- gets every Lua chat line, so these are ignored instead of reported as unknown.
-- Keep in sync with Helmsman's OnInputText (DU Flight script: src/flight.lua).
HELM_WORDS={["help"]=true,["?"]=true,ap=true,go=true,stop=true,clear=true,hud=true,hudtheme=true,
  settings=true,links=true,target=true,speed=true,stopdist=true,brakes=true,engines=true,tags=true,
  fuel=true,fuelinfo=true,fueltalents=true,landsafety=true,park=true,fhud=true,autolevel=true,
  farside=true,ahead=true,navinfo=true,["goto"]=true,["/goto"]=true,radar=true,mode=true,
  flight=true,maneuver=true,thrust=true,chat=true,hdg=true,agg=true,
  arrival=true,alt=true,autowarp=true,mass=true,planets=true,rockets=true}

-- Clear the DU map destination. setWaypoint("") makes DU print "Invalid destination:",
-- so use clearWaypoint when the API has it, otherwise leave the marker alone.
function ClearMapWaypoint()
  if system.clearWaypoint then pcall(system.clearWaypoint,false) end
end

function Trim(s) return (s or ""):match("^%s*(.-)%s*$") end
function OrgKey(n) return "org_"..n:gsub("[^%w]","_") end
function AutoName(prefix,list)
  local i=1
  while true do
    local c=prefix.."-"..i; local taken=false
    for _,v in ipairs(list) do if v.n:lower()==c:lower() then taken=true;break end end
    if not taken then return c end; i=i+1
  end
end
function BuildShipID()
  local name=construct and construct.getName() or "Ship"
  local cid=construct and tostring(construct.getId()) or ""
  if cid~="" then return name.."#"..cid:sub(-6) end
  return name
end
-- ── World markers ─────────────────────────────────────────────
-- View-only dots floating over saved WPs and over stop 1 of each route.
-- MarkerRefresh picks the nearest few (twice a second); MarkerTick projects
-- them to the pilot's view (MarkRate times a second). Same code as
-- ship_noscreen.lua, which also draws its menu there: keep the two in step.
MarkHtml,LastScreen="",nil
MarkList,MarkTotal,MarkNext={},0,0
MarkSlots={}     -- where each name was drawn last frame
MARK_NEAR=50     -- metres; closer places (where you are parked) get no marker

function HtmlEsc(s) return (tostring(s):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;")) end

function PushHud()
  local s=MarkHtml
  if s==LastScreen then return end
  LastScreen=s
  if s=="" then system.showScreen(0) else system.setScreen(s); system.showScreen(1) end
end

function MarkerRefresh()
  local cp=GetCurrentPos(); if not cp then MarkList={}; return end
  local all,seen={},{}
  -- the active target already has DU's own destination marker
  local skip=NavTarget and not NavTarget.held and NavTarget.c or nil
  local function add(kind,n,c)
    if not c or c==skip then return end
    local key=kind..n:lower().."|"..c
    if seen[key] then return end
    seen[key]=true
    local p=ParsePos(c); if not p then return end
    local d=CalcDist(cp,p); if d<MARK_NEAR then return end
    all[#all+1]={kind=kind,n=n,p=p,d=d,key=key,dt=FormatDist(d)}
  end
  local function addSet(wps,routes)
    for _,w in ipairs(wps or {}) do add("wp",w.n,w.c) end
    for _,r in ipairs(routes or {}) do
      local s=r.pts and r.pts[1]
      if s then add("route",r.n,s.c) end
    end
  end
  addSet(PersonalWPs,PersonalRoutes)
  if AwpMode then addSet(AwpWPs) end
  for _,o in ipairs(OrgNames) do local od=OrgData[o]; if od then addSet(od.wps,od.routes) end end
  table.sort(all,function(a,b) return a.d<b.d end)
  MarkTotal=#all; MarkList={}
  for i=1,math.min(MarkCount,#all) do
    MarkList[i]=all[i]
  end
end

-- World position -> screen 0-1, or nil when behind the camera or off screen
function MarkerProject(p,cam,fwd)
  local dx,dy,dz=p.x-cam[1],p.y-cam[2],p.z-cam[3]
  if dx*fwd[1]+dy*fwd[2]+dz*fwd[3]<=0 then return nil end
  -- Far targets: project a point 10 km out on the same line of sight. Same
  -- spot on screen, without relying on the game to project 200 su away.
  local x,y,z=p.x,p.y,p.z
  local d=math.sqrt(dx*dx+dy*dy+dz*dz)
  if d>10000 then local k=10000/d; x,y,z=cam[1]+dx*k,cam[2]+dy*k,cam[3]+dz*k end
  local r=library.getPointOnScreen({x,y,z})
  if not r or (r[1]==0 and r[2]==0) then return nil end
  if r[1]<0 or r[1]>1 or r[2]<0 or r[2]>1 then return nil end
  return r[1],r[2]
end

function MarkerDraw()
  local now=system.getArkTime()
  if now>=MarkNext then MarkNext=now+0.5; MarkerRefresh() end
  local W,H=system.getScreenWidth(),system.getScreenHeight()
  local cam,fwd=system.getCameraWorldPos(),system.getCameraWorldForward()
  local sc=H/1080
  local fl=math.floor
  local fs,ds,lh=fl(14*sc),fl(9*sc),fl(19*sc)
  local P=Palette
  local cW=string.format("rgb(%d,%d,%d)",fl(P.ar*255),fl(P.ag*255),fl(P.ab*255))
  local cR="rgb(255,180,60)"
  local cB=string.format("rgba(%d,%d,%d,0.55)",fl(P.bgr*255),fl(P.bgg*255),fl(P.bgb*255))

  -- Dots that land on (nearly) the same spot share one dot and one name:
  -- the nearest place, plus how many more are behind it.
  local dots={}
  for _,m in ipairs(MarkList) do
    local fx,fy=MarkerProject(m.p,cam,fwd)
    if fx then
      local x,y=fl(fx*W+0.5),fl(fy*H+0.5)
      local into
      for _,g in ipairs(dots) do
        if (g.x-x)^2+(g.y-y)^2<(12*sc)^2 then into=g; break end
      end
      if not into then dots[#dots+1]={m=m,x=x,y=y,wp=0,rt=0}
      elseif m.kind=="route" then into.rt=into.rt+1
      else into.wp=into.wp+1 end
    end
  end

  local h,lines,names,boxes,slots={},{},{},{},{}
  -- Is this box clear of the names placed so far and of everyone else's dot?
  local function free(me,x1,y1,x2,y2,pad)
    for _,b in ipairs(boxes) do
      if x1<b[3]+pad and x2>b[1]-pad and y1<b[4] and y2>b[2] then return false end
    end
    for _,g in ipairs(dots) do
      if g~=me and g.x+ds>x1-pad and g.x-ds<x2+pad and g.y+ds/2>y1 and g.y-ds/2<y2 then return false end
    end
    return true
  end
  for _,g in ipairs(dots) do
    local m,x,y=g.m,g.x,g.y
    local rt=m.kind=="route"
    local col=rt and cR or cW
    -- WP = round dot, route start = diamond
    h[#h+1]=string.format('<div style="position:absolute;left:%dpx;top:%dpx;width:%dpx;height:%dpx;background:%s;border:1px solid black;%s"></div>',
      x-ds//2,y-ds//2,ds,ds,col,rt and "transform:rotate(45deg);" or "border-radius:50%;")
    -- Name and distance only near where you are looking
    if (x-W/2)^2+(y-H/2)^2<(H*0.25)^2 then
      local more=(g.wp>0 and " +"..g.wp or "")..(g.rt>0 and " +"..g.rt..(g.rt>1 and " routes" or " route") or "")
      local nm=m.n:sub(1,24)
      local w=fl((#nm+#more+#m.dt+2)*fs*0.56)+fl(8*sc)   -- estimate, Lua can't measure text
      local off=ds//2+fl(5*sc)
      -- Right of the dot, else left, else the same one or more rows up/down.
      -- The spot used last frame wins ties, so names don't flip back and forth.
      local last=MarkSlots[m.key]
      local function try(pad)
        for i=0,17 do
          local left=i%2==1
          local r=i//2; local row=(r%2==1) and (r+1)//2 or -(r//2)
          local x1=left and x-off-w or x+off
          local y1=y-lh//2+row*(lh+fl(2*sc))
          if free(g,x1,y1,x1+w,y1+lh,i==last and 0 or pad) then return i,left,row,x1,y1 end
        end
      end
      local i,left,row,x1,y1=try(8*sc)
      if not i then i,left,row,x1,y1=try(0) end
      if i then
        slots[m.key]=i
        boxes[#boxes+1]={x1,y1,x1+w,y1+lh}
        local ex=left and x-off or x+off
        if row~=0 then
          local dx,dy=ex-x,y1+lh//2-y
          lines[#lines+1]=string.format('<div style="position:absolute;left:%dpx;top:%dpx;width:%dpx;height:1px;background:%s;opacity:0.7;transform-origin:0 0;transform:rotate(%.1fdeg);"></div>',
            x,y,fl(math.sqrt(dx*dx+dy*dy)),col,math.deg(math.atan(dy,dx)))
        end
        names[#names+1]=string.format('<div style="position:absolute;left:%dpx;top:%dpx;height:%dpx;padding:0 %dpx;background:%s;border-radius:3px;font-family:Arial;font-size:%dpx;line-height:%dpx;color:%s;white-space:nowrap;%s">%s%s&nbsp; %s</div>',
          ex,y1,lh,fl(4*sc),cB,fs,lh,col,left and "transform:translateX(-100%);" or "",HtmlEsc(nm),more,m.dt)
      end
    end
  end
  MarkSlots=slots
  MarkHtml=table.concat(lines)..table.concat(h)..table.concat(names)
end

function MarkerTick()
  if not MarkOn then return end
  local ok,err=pcall(MarkerDraw)
  if not ok then
    SetMarkers(false)
    system.print("[NAV] Markers stopped, error: "..tostring(err)); return
  end
  PushHud()
end

function SetMarkers(on)
  MarkOn=on and true or false
  MarkNext=0
  unit.stopTimer("mark_tick")
  if MarkOn then unit.setTimer("mark_tick",1/MarkRate) else MarkHtml="" end
  if databank then databank.setStringValue("markers_on",MarkOn and "1" or "0") end
  PushHud()
end

function LoadMarkers()
  local function num(k,def,lo,hi)
    local v=databank and tonumber(databank.getStringValue(k)) or def
    return math.floor(math.max(lo,math.min(hi,v)))
  end
  MarkCount=num("markers_n",10,1,50)
  MarkRate=num("markers_rate",30,5,60)
  if databank and databank.getStringValue("markers_on")=="1" then SetMarkers(true) end
end

-- markers | markers on | off | count N | rate N | test
function MarkerCommand(arg)
  local k,v=arg:match("^(%a+)%s+(%d+)$"); v=tonumber(v)
  if arg=="on" or arg=="off" then SetMarkers(arg=="on"); SetStatus("Markers: "..arg:upper())
  elseif k=="count" then
    MarkCount=math.floor(math.max(1,math.min(50,v))); MarkNext=0
    if databank then databank.setStringValue("markers_n",tostring(MarkCount)) end
    SetStatus("Markers: nearest "..MarkCount)
  elseif k=="rate" then
    MarkRate=math.floor(math.max(5,math.min(60,v)))
    if databank then databank.setStringValue("markers_rate",tostring(MarkRate)) end
    if MarkOn then SetMarkers(true) end
    SetStatus("Markers: "..MarkRate.." updates/s")
  elseif arg=="test" then
    local ok,err=pcall(function()
      MarkerRefresh()
      system.print("[NAV] Markers: "..#MarkList.." of "..MarkTotal.." in use, "..MarkRate.."/s, "..(MarkOn and "on" or "off"))
      local cam,fwd=system.getCameraWorldPos(),system.getCameraWorldForward()
      -- A point 100 m straight ahead of the camera must land mid-screen (0.5, 0.5)
      local a=library.getPointOnScreen({cam[1]+fwd[1]*100,cam[2]+fwd[2]*100,cam[3]+fwd[3]*100}) or {}
      local good=a[1] and math.abs(a[1]-0.5)<0.1 and math.abs(a[2]-0.5)<0.1
      system.print(string.format("  CAMERA CHECK: %s  (%s, %s, %s)",good and "OK" or "FAILED",tostring(a[1]),tostring(a[2]),tostring(a[3])))
      system.print(string.format("  camera is %s from the ship, forward %.2f, %.2f, %.2f",
        FormatDist(CalcDist(GetCurrentPos(),{x=cam[1],y=cam[2],z=cam[3]})),fwd[1],fwd[2],fwd[3]))
      for i=1,math.min(5,#MarkList) do
        local m=MarkList[i]
        local dot=((m.p.x-cam[1])*fwd[1]+(m.p.y-cam[2])*fwd[2]+(m.p.z-cam[3])*fwd[3])
        local side=dot>0 and "in front" or "behind you"
        local x,y=MarkerProject(m.p,cam,fwd)
        local r=library.getPointOnScreen({m.p.x,m.p.y,m.p.z}) or {}
        system.print(string.format("  %s  %s  %s  screen: %s  raw: %s, %s, %s",m.n,FormatDist(m.d),side,
          x and string.format("%.2f, %.2f",x,y) or "not in view",tostring(r[1]),tostring(r[2]),tostring(r[3])))
      end
    end)
    if not ok then system.print("[NAV] Markers test error: "..tostring(err)) end
  else
    SetStatus("Markers "..(MarkOn and "ON" or "OFF")..", nearest "..MarkCount..", "..MarkRate.."/s")
    system.print("  markers on / off  |  markers count 1-50  |  markers rate 5-60  |  markers test")
  end
  DrawScreen()
end

function SetStatus(msg,dur)
  StatusMsg=msg; StatusExpiry=system.getArkTime()+(dur or 5)
  system.print("[NAV] "..msg)
end

-- ── Theme utilities ─────────────────────────────────────────
THEME_SLOT_NAMES={"accent","background","text","header","btnNormal","btnHover","selected","route"}
THEME_SLOT_LABELS={"Accent","Background","Text","Header","Btn Normal","Btn Hover","Selected","Route"}

function HSV2RGB(h,s,v)
  h=h%360; local c=v*s; local x=c*(1-math.abs((h/60)%2-1)); local m=v-c
  local r,g,b
  if     h<60  then r,g,b=c,x,0
  elseif h<120 then r,g,b=x,c,0
  elseif h<180 then r,g,b=0,c,x
  elseif h<240 then r,g,b=0,x,c
  elseif h<300 then r,g,b=x,0,c
  else              r,g,b=c,0,x end
  return r+m,g+m,b+m
end

function RGB2HSV(r,g,b)
  local mx=math.max(r,g,b); local mn=math.min(r,g,b); local d=mx-mn
  local h,s,v=0, mx>0 and d/mx or 0, mx
  if d>0 then
    if     mx==r then h=60*((g-b)/d%6)
    elseif mx==g then h=60*((b-r)/d+2)
    else              h=60*((r-g)/d+4) end
  end
  return h,s,v
end

function Hex2RGB(hex)
  hex=hex:gsub("^#","")
  if #hex~=6 then return nil end
  local r=tonumber(hex:sub(1,2),16)
  local g=tonumber(hex:sub(3,4),16)
  local b=tonumber(hex:sub(5,6),16)
  if not r or not g or not b then return nil end
  return r/255,g/255,b/255
end

function RGB2Hex(r,g,b)
  return string.format("#%02X%02X%02X",math.floor(r*255+0.5),math.floor(g*255+0.5),math.floor(b*255+0.5))
end

function DefaultShipTheme()
  return {
    {h=195,s=1.0,v=1.0},    -- accent (cyan)
    {h=210,s=0.80,v=0.04},  -- background
    {h=0,  s=0,  v=0.82},   -- text
    {h=48, s=1.0,v=1.0},    -- header (gold)
    {h=195,s=1.0,v=0.40},   -- btnNormal
    {h=195,s=0.85,v=0.65},  -- btnHover
    {h=195,s=1.0,v=0.86},   -- selected
    {h=140,s=0.70,v=1.0},   -- route (green)
  }
end

function DeriveTheme(slots)
  local p={}
  -- Accent
  p.ar,p.ag,p.ab=HSV2RGB(slots[1].h,slots[1].s,slots[1].v)
  local mx=math.max(p.ar,p.ag,p.ab,0.001)
  p.nr,p.ng,p.nb=p.ar/mx,p.ag/mx,p.ab/mx
  -- Background
  p.bgr,p.bgg,p.bgb=HSV2RGB(slots[2].h,slots[2].s,slots[2].v)
  -- Text
  p.txr,p.txg,p.txb=HSV2RGB(slots[3].h,slots[3].s,slots[3].v)
  -- Header
  p.hdr,p.hdg,p.hdb=HSV2RGB(slots[4].h,slots[4].s,slots[4].v)
  -- Status (fixed orange for visibility)
  p.str,p.stg,p.stb=1.0,0.78,0.2
  -- Lines (derived from accent)
  p.lnr,p.lng,p.lnb=HSV2RGB(slots[1].h,slots[1].s*0.5,slots[1].v*0.4)
  -- Button normal fill + stroke
  p.bnfr,p.bnfg,p.bnfb=HSV2RGB(slots[5].h,slots[5].s,slots[5].v)
  p.bnsr,p.bnsg,p.bnsb=HSV2RGB(slots[5].h,slots[5].s*0.85,math.min(slots[5].v*1.6,1))
  -- Button hover fill + stroke
  p.bhfr,p.bhfg,p.bhfb=HSV2RGB(slots[6].h,slots[6].s,slots[6].v)
  p.bhsr,p.bhsg,p.bhsb=HSV2RGB(slots[6].h,slots[6].s*0.75,math.min(slots[6].v*1.35,1))
  -- Selection
  p.slr,p.slg,p.slb=HSV2RGB(slots[7].h,slots[7].s,slots[7].v)
  -- Route
  p.rtr,p.rtg,p.rtb=HSV2RGB(slots[8].h,slots[8].s,slots[8].v)
  p.rtdr,p.rtdg,p.rtdb=HSV2RGB(slots[8].h,slots[8].s*0.6,slots[8].v*0.35) -- route dark (sel fill)
  p.rtlr,p.rtlg,p.rtlb=HSV2RGB(slots[8].h,slots[8].s*0.5,math.min(slots[8].v*1.1,1)) -- route light (sel text)
  -- Derived panel/tab/scroll
  p.phdr,p.phdg,p.phdb=HSV2RGB(slots[1].h,slots[1].s*0.6,slots[1].v*0.12)
  p.tabr,p.tabg,p.tabb=HSV2RGB(slots[1].h,slots[1].s*0.8,slots[1].v*0.35)
  p.tbbr,p.tbbg,p.tbbb=HSV2RGB(slots[1].h,slots[1].s*0.6,slots[1].v*0.08)
  p.sbtr,p.sbtg,p.sbtb=HSV2RGB(slots[1].h,slots[1].s*0.5,slots[1].v*0.3)
  p.sbhr,p.sbhg,p.sbhb=HSV2RGB(slots[1].h,slots[1].s*0.7,slots[1].v*0.7)
  p.ftr,p.ftg,p.ftb=HSV2RGB(slots[2].h,slots[2].s*0.7,math.max(slots[2].v*1.5,0.06))
  -- Disabled button (desaturated, dark)
  p.bdfr,p.bdfg,p.bdfb=0.06,0.06,0.14
  p.bdsr,p.bdsg,p.bdsb=0.18,0.18,0.28
  p.bdtr,p.bdtg,p.bdtb=0.28,0.28,0.38  -- disabled text
  -- Dim text (number indices, inactive)
  p.dmr,p.dmg,p.dmb=p.txr*0.40,p.txg*0.40,p.txb*0.44
  p.nmr,p.nmg,p.nmb=p.txr*0.37,p.txg*0.43,p.txb*0.61  -- number text
  p.lbr,p.lbg,p.lbb=p.txr*0.51,p.txg*0.51,p.txb*0.76  -- info label
  p.tir,p.tig,p.tib=p.txr*0.67,p.txg*0.67,p.txb*0.85  -- tab inactive
  return p
end

function LoadTheme()
  if not databank then return DefaultShipTheme() end
  local name=databank.getStringValue("theme_profile_active")
  if name=="" then
    -- Migration: check if AccentR/G/B differ from defaults
    if AccentR~=0 or AccentG~=200 or AccentB~=255 then
      local r,g,b=AccentR/255,AccentG/255,AccentB/255
      local h,s,v=RGB2HSV(r,g,b)
      local slots=DefaultShipTheme()
      slots[1]={h=h,s=s,v=v}
      SaveTheme("Migrated",slots)
      return slots
    end
    return DefaultShipTheme()
  end
  local raw=databank.getStringValue("theme_p_"..name)
  if raw=="" then return DefaultShipTheme() end
  local ok,data=pcall(json.decode,raw)
  if not ok or not data then return DefaultShipTheme() end
  -- Validate: must be array of 8 {h,s,v}
  if #data<8 then return DefaultShipTheme() end
  for i=1,8 do
    if type(data[i])~="table" or not data[i].h then return DefaultShipTheme() end
  end
  return data
end

function StoreThemeProfile(name,slots)
  if not databank then return end
  name=name:gsub("[^%w%s_-]",""):sub(1,20)
  if name=="" then name="Default" end
  databank.setStringValue("theme_p_"..name,json.encode(slots))
  local raw=databank.getStringValue("theme_profile_names") or "[]"
  local ok,names=pcall(json.decode,raw)
  if not ok or type(names)~="table" then names={} end
  local found=false
  for _,n in ipairs(names) do if n==name then found=true;break end end
  if not found then table.insert(names,name) end
  databank.setStringValue("theme_profile_names",json.encode(names))
  return name
end

function SaveTheme(name,slots)
  local stored=StoreThemeProfile(name,slots)
  if not databank or not stored then return end
  databank.setStringValue("theme_profile_active",stored)
end

-- Store an incoming (network) profile without clobbering a differently-named
-- collision — same name+same content is treated as already-known (no-op rename),
-- same name+different content gets auto-suffixed ("Name-2", "Name-3", ...).
function StoreThemeProfileDedup(name,slots)
  if not databank then return end
  name=name:gsub("[^%w%s_-]",""):sub(1,20)
  if name=="" then name="Default" end
  local encoded=json.encode(slots)
  local finalName=name
  if databank.getStringValue("theme_p_"..finalName)~="" and databank.getStringValue("theme_p_"..finalName)~=encoded then
    local i=2
    repeat
      finalName=name.."-"..i
      local existing=databank.getStringValue("theme_p_"..finalName)
      i=i+1
    until existing=="" or existing==encoded
  end
  return StoreThemeProfile(finalName,slots)
end

function DeleteTheme(name)
  if not databank then return end
  databank.setStringValue("theme_p_"..name,"")
  local raw=databank.getStringValue("theme_profile_names") or "[]"
  local ok,names=pcall(json.decode,raw)
  if not ok then return end
  for i,n in ipairs(names) do if n==name then table.remove(names,i);break end end
  databank.setStringValue("theme_profile_names",json.encode(names))
  if databank.getStringValue("theme_profile_active")==name then
    databank.setStringValue("theme_profile_active",names[1] or "")
  end
end

function GetThemeProfiles()
  if not databank then return {} end
  local raw=databank.getStringValue("theme_profile_names")
  if not raw or raw=="" then return {} end
  local ok,names=pcall(json.decode,raw)
  if not ok or type(names)~="table" then return {} end
  return names
end

function GetActiveProfileName()
  if not databank then return "Default" end
  local n=databank.getStringValue("theme_profile_active")
  return n~="" and n or "Default"
end

function ExportTheme(name,slots)
  local parts={}
  for _,s in ipairs(slots) do
    table.insert(parts,string.format("%.2f,%.2f,%.2f",s.h,s.s,s.v))
  end
  return "THEME:"..name..":"..table.concat(parts,"|")
end

function ImportTheme(str)
  local prefix,name,body=str:match("^(THEME):(.-):(.*)")
  if not prefix then return nil,nil end
  local slots={}
  for part in body:gmatch("[^|]+") do
    local h,s,v=part:match("(.+),(.+),(.+)")
    h,s,v=tonumber(h),tonumber(s),tonumber(v)
    if not h then return nil,nil end
    table.insert(slots,{h=h,s=s,v=v})
  end
  if #slots~=8 then return nil,nil end
  return name,slots
end


--[[@
slot=-1
event=onStart()
args=
]]

-- ── Slot auto-detect ────────────────────────────────────────────
-- Link Screen, Databank, Receiver, Emitter to ANY of the PB's slots, in any
-- order. A second Databank (flight-script navdatabank: Arch, Saga, Helmsman) is optional and also goes
-- in any slot. Detected by probing each linked element with a harmless
-- read-only call and seeing which one succeeds — same trick as
-- tools/databank_copy.lua uses for its two databanks. Check the Lua console
-- on startup ("[NAV] slot1=... slot2=...") to confirm what got detected.
do
  -- Primary check: DU's own type introspection. getElementClass() (confirmed
  -- present on a "Modern Screen xs" via a live field dump, 2026-09-06)
  -- logs a deprecation warning in-game telling scripts to use getClass()
  -- instead — try that first, fall back to the deprecated name for older
  -- game versions that might not have getClass() yet. Either way the
  -- returned string gets a lowercase substring match, robust to exact
  -- naming we haven't seen across other screen/receiver/emitter variants.
  local function classOf(s)
    local ok,cls=pcall(function() return s.getClass() end)
    if ok and type(cls)=="string" then return cls:lower() end
    ok,cls=pcall(function() return s.getElementClass() end)
    if ok and type(cls)=="string" then return cls:lower() end
    return nil
  end
  local function probe(s)
    if not s then return nil end
    local cls=classOf(s)
    if cls then
      if cls:find("screen")   then return "screen" end
      if cls:find("databank") then return "databank" end
      if cls:find("receiver") then return "receiver" end
      if cls:find("emitter")  then return "emitter" end
    end
    -- Fallback for class names this doesn't recognize, or if
    -- getElementClass() itself isn't available on some element. Previously
    -- getRenderScript()/getScriptInput() were the primary screen check —
    -- confirmed via that field dump that NEITHER getter actually exists on
    -- a "Modern Screen xs" (only the setter halves do), which is why the
    -- old capability-probe silently misclassified a real screen as
    -- "unrecognized". getScriptOutput() (the real read counterpart DU
    -- screens expose) is checked first here as the better fallback.
    if pcall(function() return s.getScriptOutput() end)
      or pcall(function() return s.getRenderScript() end)
      or pcall(function() return s.getScriptInput() end) then return "screen" end
    if pcall(function() return s.getChannelList() end) then return "receiver" end
    if pcall(function() return s.getKeyList() end)      then return "databank" end
    return "emitter"
  end
  -- Best-effort: read the element's in-game display name (works if you've
  -- renamed it via right-click -> Rename). Wrapped in pcall so if this isn't
  -- the right method on some element type, it just silently returns nil and
  -- everything else still works — no risk from guessing wrong here.
  local function tryName(s)
    local ok,n=pcall(function() return s.getName() end)
    if ok and n and n~="" then return n end
    return nil
  end
  -- Literal slotN references only — DU's sandbox does not support building
  -- these names dynamically (e.g. _ENV["slot"..i]) and silently fails.
  -- Players connect by clicking the PB then the element (DU fills the lowest
  -- free slot automatically), so linked slots are always contiguous from 1 —
  -- plain ipairs is fine here, no gaps to worry about.
  local raw={slot1,slot2,slot3,slot4,slot5,slot6,slot7,slot8,slot9,slot10}
  local banks={}
  for i,s in ipairs(raw) do
    local kind=probe(s)
    if kind=="databank" then table.insert(banks,s)
    elseif kind=="receiver" and not receiver then receiver=s
    elseif kind=="emitter"  and not emitter  then emitter=s
    elseif kind=="screen"   and not screen   then screen=s
    end
  end
  if #banks==1 then
    databank=banks[1]
  elseif #banks>=2 then
    -- Two databanks linked. Prefer a naming hint first — rename the Arch/Saga
    -- databank in-game to include "arch", "saga", "hud", or "nav2" and it's
    -- recognized regardless of contents. Otherwise fall back to whichever
    -- already holds Navigator's own keys, and finally to slot order if both
    -- are blank and unnamed (first found = primary).
    local function looksLikeHudBank(s)
      local nm=tryName(s)
      if not nm then return false end
      local lo=nm:lower()
      return lo:find("arch") or lo:find("saga") or lo:find("hud") or lo:find("nav2") or lo:find("flight") or lo:find("helm")
    end
    local navKeys={"personal_wps","theme_profile_active","theme_profile_names","org_names"}
    local function looksPrimary(d)
      for _,k in ipairs(navKeys) do
        local ok,v=pcall(function() return d.getStringValue(k) end)
        if ok and v and v~="" then return true end
      end
      return false
    end
    -- Real Arch/Saga data is just as valid a positive signal for navdatabank
    -- as Navigator's own keys are for primary — check for it explicitly so
    -- an actually-in-use HUD databank isn't mistaken for foreign/wrong data.
    local hudKeys={"SavedLocations","SagaRoutes","SagaConf",
      "sf_target","sf_landsafety","sf_ground_range",  -- Helmsman
      "nav_ap_dest","nav_arch_dest","nav_saga_dest"}  -- written here by Navigator itself
    local function looksLikeHudData(d)
      for _,k in ipairs(hudKeys) do
        local ok,v=pcall(function() return d.getStringValue(k) end)
        if ok and v and v~="" then return true end
      end
      -- Arch stores a large number of keys with "Auto" in the name (per a
      -- live Databank_Inspector dump, 2026-09-06) — we don't know every
      -- exact key it uses, so scan the key list itself rather than relying
      -- on a fixed candidate list. (Navigator's own "autofly" key on
      -- navdatabank also matches this — harmless, since that key only ever
      -- gets written to the navdatabank side anyway.)
      local ok,list=pcall(function() return d.getKeyList() end)
      if ok and type(list)=="table" then
        -- Key-list membership also counts: Helmsman's sf_* settings and the
        -- nav_*_dest / nav_print keys stay listed even when cleared to "".
        local navOnly={nav_ap_dest=1,nav_arch_dest=1,nav_saga_dest=1,nav_print=1}
        for _,k in ipairs(list) do
          local ks=tostring(k)
          if ks:lower():find("auto") or ks:sub(1,3)=="sf_" or navOnly[ks] then return true end
        end
      end
      return false
    end
    -- Distinguishes "genuinely blank" from "has SOME data, just not ours or
    -- Arch/Saga's" — e.g. a databank reused from another script. The latter
    -- is worth flagging louder since it suggests the wrong element may be
    -- linked, not just an ambiguous fresh install.
    local function hasAnyData(d)
      local ok,list=pcall(function() return d.getKeyList() end)
      return ok and type(list)=="table" and #list>0
    end
    local pickedBy
    if looksLikeHudBank(banks[2]) and not looksLikeHudBank(banks[1]) then
      databank=banks[1]; navdatabank=banks[2]; pickedBy="name"
    elseif looksLikeHudBank(banks[1]) and not looksLikeHudBank(banks[2]) then
      databank=banks[2]; navdatabank=banks[1]; pickedBy="name"
    elseif looksPrimary(banks[2]) and not looksPrimary(banks[1]) then
      databank=banks[2]; navdatabank=banks[1]; pickedBy="contents"
    elseif looksPrimary(banks[1]) and not looksPrimary(banks[2]) then
      databank=banks[1]; navdatabank=banks[2]; pickedBy="contents"
    elseif looksLikeHudData(banks[2]) and not looksLikeHudData(banks[1]) then
      databank=banks[1]; navdatabank=banks[2]; pickedBy="contents"
    elseif looksLikeHudData(banks[1]) and not looksLikeHudData(banks[2]) then
      databank=banks[2]; navdatabank=banks[1]; pickedBy="contents"
    elseif hasAnyData(banks[1]) or hasAnyData(banks[2]) then
      databank=banks[1]; navdatabank=banks[2]; pickedBy="foreign-data"
    else
      databank=banks[1]; navdatabank=banks[2]; pickedBy="guess"
    end
    -- SlotWarningMsg is a plain global (not local) so the code further down
    -- this same handler — after StatusMsg="" resets it — can pick it up and
    -- show it on the screen too, not just the Lua console. See below.
    if pickedBy=="guess" then
      system.print("[NAV] NOTE: 2 databanks linked, both blank and unnamed — guessed which is which by slot order (see below). If that's backwards, rename your flight-script databank in-game (right-click -> Rename) to include \"flight\", \"arch\" or \"saga\", then reactivate the PB.")
      SlotWarningMsg="Check console: DB guess"
    elseif pickedBy=="foreign-data" then
      system.print("[NAV] WARNING: 2 databanks linked, but one has existing data that isn't Navigator's or a known flight script's — double check the right elements are linked (see slot list below) before trusting this setup. Guessed by slot order for now.")
      SlotWarningMsg="Check console: DB link?"
    end
  end
  local dbg={}
  for i,s in ipairs(raw) do
    local role=(s==databank and "databank") or (s==navdatabank and "navdatabank")
      or (s==receiver and "receiver") or (s==emitter and "emitter")
      or (s==screen and "screen") or "unrecognized"
    local nm=tryName(s)
    local cls=(role=="unrecognized") and classOf(s) or nil
    table.insert(dbg,"slot"..i.."="..role..(nm and ("("..nm..")") or "")..(cls and ("[class:"..cls.."]") or ""))
  end
  system.print("[NAV] "..(#dbg>0 and table.concat(dbg,"  ") or "no slots linked"))
  if not screen then system.print("[NAV] WARNING: no Screen Unit detected — this is the screen version, link one") end
end

local VERSION="v2.4.0"
Atlas        =nil
CustomAtlas ="atlas"   --export: Atlas file to load (default=atlas, set to custom filename in autoconf/custom/)
BaseChannel ="NavBase" --export: Personal base channel
CalcSpeed   =0        --export: Time Calc max speed in space in km/h. 0 = auto-detect your ship's actual max speed. Set a value to plan at a slower cruise speed instead (e.g. to save fuel).
CalcThrust  =0        --export: Time Calc total thrust in kN from ship stats (0 = use CalcAccel fallback)
CalcBrake   =0        --export: Time Calc total brake force in kN from ship stats (0 = auto-detect, fallback to thrust)
CalcAccel   =5        --export: Time Calc fallback acceleration in m/s2 — ignored if CalcThrust is set
AccentR=0    --export: Screen accent color Red 0-255 (default 0)
AccentG=200  --export: Screen accent color Green 0-255 (default 200)
AccentB=255  --export: Screen accent color Blue 0-255 (default 255)
ParkHeading=true --export: Save which way the ship faces with waypoints marked where you are, and send it to a flight script that can park facing that way (Helmsman). Untick to turn parking headings off.
AwpLockDist=5 --export: AWP mode: metres from a saved point that count as being parked on it
NavWidget=true --export: Show a "Navigator" widget in place of the board's default one. Untick to keep the default widget (shows your own PB name).

-- Runtime state
PersonalWPs     = {}
PersonalRoutes  = {}
OrgNames        = {}   -- list of known org names, in order
OrgData         = {}   -- {orgName:{wps=[],routes=[]}}
NavTarget       = nil  -- {t,n,c,tab,stopIdx}
ShipID          = ""
StatusMsg       = ""; StatusExpiry=0
if SlotWarningMsg then SetStatus(SlotWarningMsg,20) end
ActiveTab       = 0    -- 0=personal, 1..N=org index
SelWP           = ""
SelRoute        = ""
SelStop         = 0    -- >0 = viewing stops of SelRoute
ScrollWP        = 0
ScrollRT        = 0
ListSearch      = ""     -- "search NAME": filters every list
SortNear        = false  -- lists nearest first instead of by name
ListOrders      = {}     -- order each list is being shown in (see ListView)
ListTouched     = 0      -- when the screen was last clicked
CurrentPos      = nil
SyncReceived    = 0
LastScreenOut   = ""
SyncOrgName     = ""   -- org name being synced right now
SyncContext     = "personal"  -- routing target during a base sync
SyncingChannel  = ""          -- channel we're currently syncing from (open for duration of sync)
PushQueue    = {}
PushQueueCh  = ""
PushQueueIdx = 1
PushSending  = false
AutoFly      = false
PendingAction   = ""   -- guided chat action (rename/setpos/newroute/addstop)
PendingTarget   = ""   -- context for pending action

-- Theme state
ShowThemePicker = false
ShowFirstSync   = false
ShowSettings    = false
ShowHelp        = false  -- on-screen help (chat may not reach a switch-started board)
PickStops       = false   -- ADD STOP pick mode: clicking a WP appends it to SelRoute
DelArmKey       = ""; DelArmUntil=0  -- DELETE button: first click arms, second click within 5 s deletes
ThemeSlots      = nil   -- loaded on init
Palette         = nil   -- derived from ThemeSlots
PickerElem      = 1     -- 1-8, which slot is being edited
PickerProfileScroll = 0

-- ── Databank ──────────────────────────────────────────────────
function LoadData()
  if not databank then PersonalWPs={};PersonalRoutes={};return end
  local function jd(k) local v=databank.getStringValue(k); return (v and v~="") and json.decode(v) or nil end
  PersonalWPs    = jd("personal_wps")    or {}
  PersonalRoutes = jd("personal_routes") or {}
  OrgNames       = jd("org_names")       or {}
  OrgData        = {}
  for _,org in ipairs(OrgNames) do
    local k=OrgKey(org)
    OrgData[org]={wps=jd(k.."_wps") or {}, routes=jd(k.."_routes") or {}, channel=databank.getStringValue(k.."_ch") or ""}
  end
  NavTarget = jd("nav_target")
  AutoFly   = (databank.getStringValue("autofly")=="1")
  SortNear  = (databank.getStringValue("sort_near")=="1")
  ShipID = BuildShipID()
end

function SaveData()
  if not databank then return end
  databank.setStringValue("personal_wps",    json.encode(PersonalWPs))
  databank.setStringValue("personal_routes", json.encode(PersonalRoutes))
  databank.setStringValue("org_names",       json.encode(OrgNames))
  for _,org in ipairs(OrgNames) do
    local k=OrgKey(org)
    databank.setStringValue(k.."_wps",    json.encode(OrgData[org].wps))
    databank.setStringValue(k.."_routes", json.encode(OrgData[org].routes))
    databank.setStringValue(k.."_ch",     OrgData[org].channel or "")
  end
  databank.setStringValue("nav_target", NavTarget and json.encode(NavTarget) or "")
  databank.setStringValue("autofly", AutoFly and "1" or "0")
end

-- ── Tab helpers ───────────────────────────────────────────────
function GetTabWPs()
  if ActiveTab==0 then return PersonalWPs end
  local org=OrgNames[ActiveTab]; return org and OrgData[org] and OrgData[org].wps or {}
end
function GetTabRoutes()
  if ActiveTab==0 then return PersonalRoutes end
  local org=OrgNames[ActiveTab]; return org and OrgData[org] and OrgData[org].routes or {}
end
function GetTabName()
  if ActiveTab==0 then return "Personal" end
  return OrgNames[ActiveTab] or "Org"
end
function GetTabOrgChannel()
  if ActiveTab==0 then return nil end
  local org=OrgNames[ActiveTab]
  if org and OrgData[org] and OrgData[org].channel~="" then
    return OrgData[org].channel
  end
  return nil
end

-- ── WP management ────────────────────────────────────────────
-- here=true: posStr is where the ship is now, so h (maybe nil) replaces the heading.
function TabAddWP(name,posStr,tab,here,h)
  local list=(tab==0) and PersonalWPs or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].wps)
  if not list then SetStatus("Invalid tab") return false end
  for _,wp in ipairs(list) do
    if wp.n:lower()==name:lower() then
      wp.c=posStr
      if here then wp.h=h end
      if NavTarget and NavTarget.t=="wp" and NavTarget.n:lower()==name:lower() then NavTarget.c=posStr; if NavTarget.held then LastMapWP=posStr else UpdateWaypoint() end end
      SaveData(); SetStatus("Updated: "..wp.n); return true
    end
  end
  table.insert(list,{n=name,c=posStr,h=here and h or nil})
  table.sort(list,function(a,b) return a.n:lower()<b.n:lower() end)
  SaveData(); SetStatus("Saved WP: "..name..((here and h) and string.format("  (facing %.0f°)",h) or "")); return true
end

-- What the DELETE button would remove now: kind ("wp"/"stop"/"route"), a key
-- that changes with the selection (so a new selection disarms it), and a label.
function DelSelTarget()
  if ActiveTab==#OrgNames+1 then return nil end   -- ATLAS tab: nothing to delete
  if SelWP~="" then return "wp","wp:"..SelWP,"WP: "..SelWP end
  local nStops=0
  for _,r in ipairs(GetTabRoutes()) do if r.n==SelRoute then nStops=#r.pts end end
  if SelRoute~="" and SelStop>0 and SelStop<=nStops then return "stop","stop:"..SelRoute..":"..SelStop,"stop "..SelStop.." of "..SelRoute end
  if SelRoute~="" then return "route","route:"..SelRoute,"route: "..SelRoute end
end
function DelArmed()
  local _,key=DelSelTarget()
  return key~=nil and key==DelArmKey and system.getArkTime()<DelArmUntil
end
-- DELETE button click or chat "del": arm on the first, delete on the second.
function DelSelected(fromChat)
  local kind,key,lbl=DelSelTarget()
  if not kind then SetStatus("Select a WP, route or stop first") return end
  if kind=="wp" then
    for _,wp in ipairs(GetTabWPs()) do
      if wp.n==SelWP and wp.lk then SetStatus("Locked: unlock "..SelWP.." before deleting it") return end
    end
  end
  if not DelArmed() then
    local dur=fromChat and 15 or 5
    DelArmKey=key; DelArmUntil=system.getArkTime()+dur
    SetStatus((fromChat and "Type del again to delete " or "Click CONFIRM to delete ")..lbl,dur) return
  end
  DelArmKey=""; DelArmUntil=0
  if kind=="wp" then TabDelWP(SelWP,ActiveTab); SelWP=""
  elseif kind=="stop" then DelStop(SelRoute,SelStop,ActiveTab)
  else TabDelRoute(SelRoute,ActiveTab); SelRoute=""; SelStop=0 end
end

function TabDelWP(name,tab)
  local list=(tab==0) and PersonalWPs or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].wps)
  if not list then return false end
  for i,wp in ipairs(list) do
    if wp.n:lower()==name:lower() then
      table.remove(list,i)
      if SelWP==name then SelWP="" end
      if NavTarget and NavTarget.t=="wp" and NavTarget.n:lower()==name:lower() and NavTarget.tab==tab then
        NavTarget=nil
      end
      SaveData(); SetStatus("Deleted WP: "..name); return true
    end
  end
  SetStatus("WP not found: "..name); return false
end

function TabRenameWP(oldName,newName,tab)
  local list=(tab==0) and PersonalWPs or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].wps)
  if not list then return end
  for _,v in ipairs(list) do if v.n:lower()==newName:lower() and v.n:lower()~=oldName:lower() then SetStatus("Name already exists: "..newName) return end end
  for _,wp in ipairs(list) do
    if wp.n:lower()==oldName:lower() then
      wp.n=newName
      if SelWP==oldName then SelWP=newName end
      if NavTarget and NavTarget.t=="wp" and NavTarget.n:lower()==oldName:lower() and NavTarget.tab==tab then NavTarget.n=newName end
      table.sort(list,function(a,b) return a.n:lower()<b.n:lower() end)
      SaveData(); SetStatus("Renamed to: "..newName); return
    end
  end
  SetStatus("WP not found: "..oldName)
end

-- ── Route management ─────────────────────────────────────────
function TabAddRoute(name,tab)
  local list=(tab==0) and PersonalRoutes or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].routes)
  if not list then SetStatus("Invalid tab") return false end
  for _,r in ipairs(list) do if r.n:lower()==name:lower() then SetStatus("Route exists: "..name) return false end end
  table.insert(list,{n=name,pts={}})
  table.sort(list,function(a,b) return a.n:lower()<b.n:lower() end)
  SaveData(); SetStatus("Route created: "..name); return true
end

function TabDelRoute(name,tab)
  local list=(tab==0) and PersonalRoutes or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].routes)
  if not list then return false end
  for i,r in ipairs(list) do
    if r.n:lower()==name:lower() then
      table.remove(list,i)
      if SelRoute==name then SelRoute="";SelStop=0 end
      if NavTarget and NavTarget.t=="route" and NavTarget.n:lower()==name:lower() and NavTarget.tab==tab then NavTarget=nil end
      SaveData(); SetStatus("Route deleted: "..name); return true
    end
  end
  SetStatus("Route not found: "..name); return false
end

function TabRenameRoute(oldName,newName,tab)
  local list=(tab==0) and PersonalRoutes or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].routes)
  if not list then return end
  for _,v in ipairs(list) do if v.n:lower()==newName:lower() and v.n:lower()~=oldName:lower() then SetStatus("Name exists: "..newName) return end end
  for _,r in ipairs(list) do
    if r.n:lower()==oldName:lower() then
      r.n=newName
      if SelRoute==oldName then SelRoute=newName end
      if NavTarget and NavTarget.t=="route" and NavTarget.n:lower()==oldName:lower() and NavTarget.tab==tab then NavTarget.n=newName end
      table.sort(list,function(a,b) return a.n:lower()<b.n:lower() end)
      SaveData(); SetStatus("Renamed to: "..newName); return
    end
  end
  SetStatus("Route not found: "..oldName)
end

-- Resolve a stop argument: either a WP name or a raw ::pos{}
function ResolveStopCoords(arg,wps)
  if ParsePos(arg) then return arg,arg end
  for _,wp in ipairs(wps) do
    if wp.n:lower()==arg:lower() then return wp.c,wp.n,wp.h end
  end
  return nil,nil
end

function AddStop(routeName,arg,tab)
  local routes=(tab==0) and PersonalRoutes or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].routes)
  local wps   =(tab==0) and PersonalWPs    or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].wps)
  if not routes then return end
  for _,r in ipairs(routes) do
    if r.n:lower()==routeName:lower() then
      local c,lbl,sh=ResolveStopCoords(arg,wps)
      if not c then SetStatus("Not a WP name or ::pos{}") return end
      table.insert(r.pts,{c=c,label=lbl,h=sh})
      if SelRoute:lower()==r.n:lower() then SelStop=#r.pts end  -- show the new stop
      SaveData(); SetStatus("Stop "..#r.pts.." added to "..r.n..(PickStops and "  —  click more, or DONE ADDING" or "  —  ADD STOP again for the next one"),8)
      return #r.pts
    end
  end
  SetStatus("Route not found: "..routeName)
end

-- Add several stops in order: "WP1; WP2; ::pos{...}"  (';' separates stops)
function AddStops(routeName,list,tab)
  local parts={}
  for part in (list..";"):gmatch("([^;]*);") do
    part=Trim(part); if part~="" then table.insert(parts,part) end
  end
  if #parts==0 then SetStatus("Nothing to add — give a WP name or ::pos{}") return end
  if #parts==1 then return AddStop(routeName,parts[1],tab) end
  local added,bad,total=0,{},0
  for _,part in ipairs(parts) do
    local n=AddStop(routeName,part,tab)
    if n then added=added+1; total=n
    elseif StatusMsg:find("Route not found",1,true) then return
    else table.insert(bad,part) end
  end
  local msg="Added "..added.." stops to "..routeName..(added>0 and " ("..total.." total)" or "")
  if #bad>0 then msg=msg.."  —  not found: "..table.concat(bad,", ") end
  SetStatus(msg,8)
end

function DelStop(routeName,idx,tab)
  local routes=(tab==0) and PersonalRoutes or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].routes)
  if not routes then return end
  for _,r in ipairs(routes) do
    if r.n:lower()==routeName:lower() then
      if idx<1 or idx>#r.pts then SetStatus("Stop index out of range") return end
      table.remove(r.pts,idx)
      if SelStop==idx then SelStop=math.max(0,idx-1) end
      if NavTarget and NavTarget.t=="route" and NavTarget.n:lower()==routeName:lower() then
        if NavTarget.stopIdx>=#r.pts then NavTarget.stopIdx=math.max(1,#r.pts) end
        if #r.pts>0 then NavTarget.c=r.pts[NavTarget.stopIdx].c end
      end
      SaveData(); SetStatus("Stop "..idx.." removed"); return
    end
  end
end

-- ── Navigation ───────────────────────────────────────────────
function GetCurrentPos()
  local p=construct.getWorldPosition(); if p then return {x=p[1],y=p[2],z=p[3]} end
  return nil
end
function GetCurrentPosStr()
  local p=GetCurrentPos(); if not p then return nil end
  return string.format("::pos{0,0,%.4f,%.4f,%.4f}",p.x,p.y,p.z)
end
-- ── Parking heading (Helmsman reads nav_ap_dest NAME|::pos{..}|hdg=N) ──
-- Compass degrees the nose points: 0 = north (toward the planet's +Z pole),
-- 90 = east. "Up" comes from the atlas planet centre, not gravity (an AGG
-- upsets the gravity reading). nil with no planet within 2 SU of the
-- surface, nose straight up/down, or at a pole. Matches Helmsman's "hdg".
function ShipHeading()
  if not Atlas then return nil end
  local p=construct.getWorldPosition(); local f=construct.getWorldOrientationForward()
  if not p or not f then return nil end
  local u,best
  for _,sys in pairs(Atlas) do for _,b in pairs(sys) do
    if type(b)=="table" and b.center and b.radius then
      local dx,dy,dz=p[1]-b.center[1],p[2]-b.center[2],p[3]-b.center[3]
      local d=math.sqrt(dx*dx+dy*dy+dz*dz); local alt=d-b.radius
      if d>0 and alt<400000 and (not best or alt<best) then best=alt; u={dx/d,dy/d,dz/d} end
    end
  end end
  if not u then return nil end
  local nx,ny,nz=-u[3]*u[1],-u[3]*u[2],1-u[3]*u[3]          -- Z minus its "up" part
  local k=f[1]*u[1]+f[2]*u[2]+f[3]*u[3]
  local fx,fy,fz=f[1]-k*u[1],f[2]-k*u[2],f[3]-k*u[3]       -- forward minus its "up" part
  local nl=math.sqrt(nx*nx+ny*ny+nz*nz); local fl=math.sqrt(fx*fx+fy*fy+fz*fz)
  if nl<0.05 or fl<0.05 then return nil end
  nx,ny,nz=nx/nl,ny/nl,nz/nl; fx,fy,fz=fx/fl,fy/fl,fz/fl
  local ex,ey,ez=ny*u[3]-nz*u[2],nz*u[1]-nx*u[3],nx*u[2]-ny*u[1]   -- east = north x up
  return math.deg(math.atan(fx*ex+fy*ey+fz*ez,fx*nx+fy*ny+fz*nz))%360
end
-- Heading to save with a WP marked where the ship is (nil when off or unusable).
function HdgCapture()
  if not ParkHeading then return nil end
  local ok,h=pcall(ShipHeading)
  if not ok or not h then return nil end
  return (math.floor(h*10+0.5)/10)%360
end
function HdgSuffix(h)
  h=tonumber(h)
  return (ParkHeading and h) and string.format("|hdg=%.1f",h) or ""
end
-- Sync/push merge: a new spot brings its own heading (or none); the same spot
-- only changes heading when the sender has one.
function MergeHdg(e,wp)
  if wp.h~=nil or e.c~=wp.c then e.h=tonumber(wp.h) end
end
-- "heading NAME > N|here|clear" (also the screen's selected-WP form)
function SetWPHeading(list,name,arg)
  if not ParkHeading then SetStatus("Parking headings are off (ParkHeading export)") return end
  local wp
  for _,v in ipairs(list or {}) do if v.n:lower()==name:lower() then wp=v break end end
  if not wp then SetStatus("WP not found: "..name) return end
  arg=Trim(arg or ""):lower():gsub("°","")
  local h
  if arg=="clear" or arg=="off" or arg=="none" then h=nil
  elseif arg=="here" then
    h=HdgCapture()
    if not h then SetStatus("No heading here (no planet nearby, nose up/down, or at a pole)") return end
  else
    h=tonumber(arg)
    if not h then SetStatus("Usage: heading NAME > N (0-360), here, or clear") return end
    h=(math.floor(h*10+0.5)/10)%360
  end
  wp.h=h
  if NavTarget and NavTarget.t=="wp" and NavTarget.n:lower()==wp.n:lower() then NavTarget.h=h end
  SaveData()
  SetStatus(h and string.format("%s parks facing %.0f°",wp.n,h) or (wp.n..": no parking heading"))
end
-- "heading" alone: report which way the nose points now
function ReportHeading()
  local ok,h=pcall(ShipHeading)
  local msg=(ok and h) and string.format("Facing %.0f° (0 = north, 90 = east)",h) or "No heading here (no planet nearby, nose up/down, or at a pole)"
  system.print("[NAV] "..msg); SetStatus(msg)
end
-- Put the nav target on the DU map. Called when the target is chosen or changes.
function UpdateWaypoint()
  if NavTarget and NavTarget.c and NavTarget.c~="" then
    system.setWaypoint(NavTarget.c); LastMapWP=NavTarget.c
  end
end
-- Timer version: only pushes when the target changed (e.g. Auto Fly advanced a stop).
-- Re-sending every tick overrode any destination the player set on the map themselves.
function SyncMapWaypoint()
  if NavTarget and NavTarget.c and NavTarget.c~="" and NavTarget.c~=LastMapWP then UpdateWaypoint() end
end
-- Only for a clear by the player (button, menu, nav off). Restart and arrival
-- reset NavTarget themselves, so they never tell the flight script to stop.
function ClearWaypoint()
  NavTarget=nil; LastMapWP=nil; ClearMapWaypoint(); SaveData()
  -- Helmsman drops its target (and stops its autopilot) on exactly "clear"
  if navdatabank then navdatabank.setStringValue("nav_ap_dest","clear") end
end
-- Startup: the saved target is only shown in Navigator ("held"). It is not put
-- on the map or sent to a flight script until the player picks it again, so a
-- restart never overrides a destination set some other way. If the ship is
-- already there (arrived before the PB was stopped), it is cleared instead.
ARRIVED_DIST=200  -- metres; small so nearby WPs (e.g. 1 km apart at a base) are kept
function RestoreWaypoint()
  if not (NavTarget and NavTarget.c and NavTarget.c~="") then return end
  local d=CalcDist(GetCurrentPos(),ParsePos(NavTarget.c))
  local lastStop=NavTarget.t~="route" or (NavTarget.stopIdx or 1)>=(NavTarget.stopTotal or 1)
  if d and d<ARRIVED_DIST and lastStop then
    system.print("[NAV] Already at "..(NavTarget.n or "target").." - nav cleared")
    NavTarget=nil; LastMapWP=nil; SaveData(); return
  end
  NavTarget.held=true; LastMapWP=NavTarget.c  -- LastMapWP: stops the timer pushing it to the map
  system.print("[NAV] Saved target: "..(NavTarget.n or "?").." (not on map - pick it again to fly there)")
end
-- Picking the held route again resumes at the saved stop instead of stop 1
function HeldRouteStop(name,tab,startStop)
  local h=NavTarget
  if h and h.held and h.t=="route" and h.tab==tab and h.n:lower()==name:lower() and (startStop or 1)==1 then
    return h.stopIdx
  end
  return startStop
end

-- ::pos{} of an atlas body's centre by its (English) name, or nil.
function AtlasBodyPos(name)
  if not Atlas or not name then return nil end
  for _,sys in pairs(Atlas) do
    for _,body in pairs(sys) do
      local nm=type(body.name)=="table" and body.name[1] or body.name
      if nm==name and body.center then
        local c=body.center
        return string.format("::pos{0,0,%.4f,%.4f,%.4f}",c[1],c[2],c[3])
      end
    end
  end
  return nil
end

function SendAutopilot(name, coords, hdg)
  if not coords or coords=="" then return end
  -- HUD databank integration: write to shared databank (slot 4, optional)
  -- Arch HUD reads nav_arch_dest; Saga HUD reads nav_saga_dest;
  -- Helmsman (flight script) reads nav_ap_dest (and clears it after reading)
  if navdatabank then
    local dest = (name or "Navigator").."|"..coords
    navdatabank.setStringValue("nav_arch_dest", dest)
    navdatabank.setStringValue("nav_saga_dest", dest)
    navdatabank.setStringValue("nav_ap_dest", dest..HdgSuffix(hdg))  -- only Helmsman reads |hdg=
    navdatabank.setStringValue("autofly", AutoFly and "1" or "0")
    system.print("[NAV] sent to HUD bank: "..(name or "Navigator"))
  end
end

function SetNavWP(name,tab)
  local list=(tab==0) and PersonalWPs or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].wps) or {}
  for _,wp in ipairs(list) do
    if wp.n:lower()==name:lower() then
      NavTarget={t="wp",n=wp.n,c=wp.c,tab=tab}
      SaveData(); UpdateWaypoint()
      SendAutopilot(wp.n, wp.c, wp.h)
      SetStatus("Navigating: "..wp.n)
      return true
    end
  end
  SetStatus("WP not found: "..name); return false
end

function SetNavRoute(name,tab,startStop)
  local list=(tab==0) and PersonalRoutes or (OrgData[OrgNames[tab]] and OrgData[OrgNames[tab]].routes) or {}
  for _,r in ipairs(list) do
    if r.n:lower()==name:lower() then
      if #r.pts==0 then SetStatus("Route has no stops") return false end
      local idx=HeldRouteStop(r.n,tab,startStop) or 1
      if idx>#r.pts then idx=1 end
      NavTarget={t="route",n=r.n,c=r.pts[idx].c,tab=tab,stopIdx=idx,stopTotal=#r.pts}
      SaveData(); UpdateWaypoint()
      local stopLabel=r.n.." stop "..idx.."/"..#r.pts
      SendAutopilot(stopLabel, r.pts[idx].c, r.pts[idx].h)
      SetStatus("Route: "..stopLabel)
      return true
    end
  end
  SetStatus("Route not found: "..name); return false
end

function NextStop()
  if not NavTarget or NavTarget.t~="route" then SetStatus("Not navigating a route") return end
  local routes=(NavTarget.tab==0) and PersonalRoutes or (OrgData[OrgNames[NavTarget.tab]] and OrgData[OrgNames[NavTarget.tab]].routes) or {}
  for _,r in ipairs(routes) do
    if r.n:lower()==NavTarget.n:lower() then
      local idx=NavTarget.stopIdx+1
      if idx>#r.pts then SetStatus("Already at last stop ("..r.n..")") return end
      NavTarget.stopIdx=idx; NavTarget.c=r.pts[idx].c; NavTarget.stopTotal=#r.pts; NavTarget.held=nil
      SaveData(); UpdateWaypoint()
      local stopLabel=r.n.." stop "..idx.."/"..#r.pts
      SendAutopilot(stopLabel, r.pts[idx].c, r.pts[idx].h)
      SetStatus("Stop "..idx.."/"..#r.pts.."  "..(r.pts[idx].label or r.pts[idx].c:sub(1,30))); return
    end
  end
end

function PrevStop()
  if not NavTarget or NavTarget.t~="route" then return end
  local routes=(NavTarget.tab==0) and PersonalRoutes or (OrgData[OrgNames[NavTarget.tab]] and OrgData[OrgNames[NavTarget.tab]].routes) or {}
  for _,r in ipairs(routes) do
    if r.n:lower()==NavTarget.n:lower() then
      local idx=NavTarget.stopIdx-1
      if idx<1 then SetStatus("Already at first stop") return end
      NavTarget.stopIdx=idx; NavTarget.c=r.pts[idx].c; NavTarget.stopTotal=#r.pts; NavTarget.held=nil
      SaveData(); UpdateWaypoint()
      local stopLabel=r.n.." stop "..idx.."/"..#r.pts
      SendAutopilot(stopLabel, r.pts[idx].c, r.pts[idx].h)
      SetStatus("Stop "..idx.."/"..#r.pts.."  "..(r.pts[idx].label or r.pts[idx].c:sub(1,30))); return
    end
  end
end

-- ── Sync / Push ──────────────────────────────────────────────
function GetPlayerID()
  local pid=player and tostring(player.getId()) or "0"
  return pid
end
function GetPlayerName()
  return (player and player.getName()) or "Unknown"
end

function UpdateChannels()
  if not receiver then return end
  local chs={BaseChannel}
  if SyncingChannel~="" then table.insert(chs,SyncingChannel) end
  if AwpMode then table.insert(chs,AwpChannel()) end
  receiver.setChannelList(chs)
end


function RequestSync(ch)
  if not emitter then SetStatus("No emitter") return end
  if ch~=BaseChannel then SyncingChannel=ch; SyncOrgName=""; UpdateChannels() end
  emitter.send(ch,"<RequestSync>"..ShipID.."|pid:"..GetPlayerID().."|pname:"..GetPlayerName())
  SetStatus("Sync requested on "..ch)
end

function PushToChannel(ch,wps,routes)
  if not emitter then SetStatus("No emitter") return end
  PushQueue={}
  for _,wp in ipairs(wps) do
    if not wp.lk then table.insert(PushQueue,{type="wp",  data={n=wp.n,c=wp.c,h=wp.h}}) end
  end
  for _,r in ipairs(routes) do
    table.insert(PushQueue,{type="route",data={n=r.n,pts=r.pts}})
  end
  if #PushQueue==0 then SetStatus("Nothing to push") return end
  PushQueueCh=ch; PushQueueIdx=1; PushSending=true
  -- Send auth header first so base can verify before accepting items
  emitter.send(ch,"<PushAuth>"..ShipID.."|pid:"..GetPlayerID().."|pname:"..GetPlayerName().."|count:"..#PushQueue)
  SetStatus("Pushing "..#PushQueue.." items to "..ch.."...")
  unit.setTimer("push_tick",0.25)
end

-- ── Org registry ─────────────────────────────────────────────
function EnsureOrg(name, ch)
  -- If another entry already owns this channel, rename it to the real name
  if ch and ch~="" then
    for i,v in ipairs(OrgNames) do
      if OrgData[v] and OrgData[v].channel==ch and v~=name then
        -- Another entry owns this channel — check if real name already exists
        local nameExists=false
        for _,e in ipairs(OrgNames) do if e==name then nameExists=true; break end end
        if nameExists then
          -- Real entry exists; just remove the stale placeholder and fix channel
          if OrgData[name] then OrgData[name].channel=ch end
          OrgData[v]=nil; table.remove(OrgNames,i)
        else
          OrgData[name]=OrgData[v]; OrgData[v]=nil; OrgNames[i]=name
        end
        SaveData(); return
      end
    end
  end
  for _,v in ipairs(OrgNames) do if v==name then
    -- Already exists — just ensure channel is stored
    if ch and ch~="" and OrgData[v] and OrgData[v].channel=="" then OrgData[v].channel=ch; SaveData() end
    return
  end end
  table.insert(OrgNames,name)
  OrgData[name]={wps={},routes={},channel=ch or ""}
  SaveData()
end

-- ── Mark current position ─────────────────────────────────────
function MarkWP()
  local p=GetCurrentPosStr()
  if not p then SetStatus("No position — is construct linked?") return end
  local wps=GetTabWPs()
  TabAddWP(AutoName("WP",wps),p,ActiveTab,true,HdgCapture())
end

function MarkRouteStop()
  local p=GetCurrentPosStr()
  if not p then SetStatus("No position (core connected?)") return end
  if SelRoute=="" then SetStatus("Select a route first, then Mark Stop") return end
  AddStop(SelRoute,p,ActiveTab)
end

-- ── Screen ───────────────────────────────────────────────────
function RefreshTheme()
  Palette=DeriveTheme(ThemeSlots)
end

function DrawScreen()
  if not screen then return end
  if not Palette then Palette=DeriveTheme(ThemeSlots or DefaultShipTheme()) end
  local which=ShowThemePicker and "picker" or "screen"
  local builder=ShowThemePicker and BuildPickerScript or (AwpMode and not ShowSettings and not ShowHelp) and BuildAwpScreen or BuildScreenScript
  local ok,result=pcall(builder)
  if not ok then system.print("[NAV] "..which.." err: "..tostring(result)); return end
  local ok2,err=pcall(function() screen.setRenderScript(result) end)
  if not ok2 then system.print("[NAV] setScript err: "..tostring(err)) end
end

-- Does a waypoint, route (by its name or a stop's) or body match the search?
function ListMatch(e)
  local q=ListSearch:lower()
  if q=="" or e.n:lower():find(q,1,true) then return true end
  for _,s in ipairs(e.pts or {}) do
    if (s.label or ""):lower():find(q,1,true) then return true end
  end
  return false
end

-- A list as the screen shows it: filtered by the search, nearest first if chosen
-- (a route counts from its first stop). The order is worked out again when a tab is
-- opened, or after 15 s without a click, so rows don't move while you're clicking.
function ListView(key,list,cp)
  local out={}
  for _,e in ipairs(list) do if ListMatch(e) then out[#out+1]=e end end
  if not SortNear then return out end
  local now=system.getArkTime()
  local rank=ListOrders[key]
  if rank and not PickStops and now-ListTouched>15 and now-rank.at>15 then rank=nil end
  if not rank then
    local d={}
    for _,e in ipairs(out) do
      local tp=ParsePos(e.c or (e.pts and e.pts[1] and e.pts[1].c))
      d[e]=(cp and tp) and CalcDist(cp,tp) or math.huge
    end
    table.sort(out,function(a,b)
      if d[a]~=d[b] then return d[a]<d[b] end
      return a.n:lower()<b.n:lower()
    end)
    rank={by={},at=now}
    for i,e in ipairs(out) do rank.by[e.n:lower()]=i end
    ListOrders[key]=rank
    return out
  end
  table.sort(out,function(a,b)
    local ra,rb=rank.by[a.n:lower()] or math.huge,rank.by[b.n:lower()] or math.huge
    if ra~=rb then return ra<rb end
    return a.n:lower()<b.n:lower()
  end)
  return out
end

function SetSort(near)
  SortNear=near; ListOrders={}; ScrollWP=0; ScrollRT=0
  if databank then databank.setStringValue("sort_near",near and "1" or "0") end
  SetStatus("Lists: "..(near and "nearest first" or "by name"))
end

function AtlasBodies()
  local bodies={}
  for _,sys in pairs(Atlas or {}) do
    for _,body in pairs(sys) do
      local nm=type(body.name)=="table" and body.name[1] or body.name
      if type(nm)=="string" and nm~="" and body.center then
        local c=body.center
        table.insert(bodies,{n=nm,c=string.format("::pos{0,0,%.4f,%.4f,%.4f}",c[1],c[2],c[3])})
      end
    end
  end
  table.sort(bodies,function(a,b) return a.n:lower()<b.n:lower() end)
  return bodies
end

-- "search NAME": stay on the open tab if it has a match, else go to the first that does.
function SearchLists(q)
  ListOrders={}; ScrollWP=0; ScrollRT=0; SelWP=""; SelRoute=""; SelStop=0; PickStops=false
  ListSearch=q
  if q=="" then SetStatus("Search cleared") return end
  local function count(list) local n=0; for _,e in ipairs(list or {}) do if ListMatch(e) then n=n+1 end end; return n end
  local hits={{tab=0,name="Personal",n=count(PersonalWPs)+count(PersonalRoutes)}}
  for i,o in ipairs(OrgNames) do
    local od=OrgData[o] or {}
    hits[#hits+1]={tab=i,name=o,n=count(od.wps)+count(od.routes)}
  end
  hits[#hits+1]={tab=#OrgNames+1,name="ATLAS",n=count(AtlasBodies())}
  local go,found=nil,{}
  for _,h in ipairs(hits) do
    if h.n>0 then
      if not go or h.tab==ActiveTab then go=h.tab end
      found[#found+1]=h.name.." "..h.n
    end
  end
  if not go then ListSearch=""; SetStatus("Nothing found: "..q) return end
  ActiveTab=go
  SetStatus("Found "..table.concat(found,", ").."  (search = show all)",10)
end

-- ── AWP mode ─────────────────────────────────────────────────
-- For a small work ship: the screen becomes big buttons for its own list of
-- points. They live in AwpWPs, apart from Personal and org places, so the normal
-- SYNC and PUSH never touch them. In a point: by = ShipID of the ship that locked
-- it, b = its name on the base (nil = not sent yet), d = changed since the last
-- sync, f = force the unlock. AwpDel = deleted here, still to tell the base.
AwpMode=false; AwpWPs={}; AwpEdit=false; AwpPage=0
-- Your own base and every org have a separate list: AwpSrc = the org's channel, "" =
-- your base. AwpWPs, AwpDel and AwpId always belong to the list being shown.
AwpSrc=""
AwpDel={}; AwpId=""; AwpQ={}; AwpIn=nil; AwpUntil=nil   -- AwpUntil: a sync is running, give up then

function AwpKey(k) return AwpSrc=="" and "awp_"..k or "awp_"..k.."_"..AwpSrc end
function AwpSources()
  local out={{ch="",n="My base"}}
  for _,o in ipairs(OrgNames) do
    local ch=OrgData[o] and OrgData[o].channel or ""
    if ch~="" then out[#out+1]={ch=ch,n=o} end
  end
  return out
end
function AwpNextList()
  local l=AwpSources(); local at=1
  for i,x in ipairs(l) do if x.ch==AwpSrc then at=i end end
  local x=l[at%#l+1]
  AwpSrc=x.ch; AwpPage=0; AwpEdit=false
  if databank then databank.setStringValue("awp_src",AwpSrc) end
  AwpLoadList(); UpdateChannels(); SetStatus("Pads: "..x.n)
end
function SaveAwp()
  if not databank then return end
  databank.setStringValue(AwpKey("wps"),json.encode(AwpWPs))
  databank.setStringValue(AwpKey("del"),json.encode(AwpDel))
  databank.setStringValue(AwpKey("id"),AwpId)
  databank.setStringValue("awp_on",AwpMode and "1" or "0")
end
function LoadAwp()
  if not databank then return end
  AwpSrc=""
  local src=databank.getStringValue("awp_src")
  for _,x in ipairs(AwpSources()) do if x.ch==src then AwpSrc=src end end   -- unless that org is gone
  AwpMode=(databank.getStringValue("awp_on")=="1")
  AwpLoadList()
end
function AwpLoadList()
  AwpWPs={}; AwpDel={}; AwpId=""
  if not databank then return end
  local function get(k)
    local ok,l=pcall(json.decode,databank.getStringValue(k) or "")
    return (ok and type(l)=="table") and l or {}
  end
  AwpWPs=get(AwpKey("wps")); AwpDel=get(AwpKey("del")); AwpId=databank.getStringValue(AwpKey("id")) or ""
end
function AwpFind(name)
  for i,w in ipairs(AwpWPs) do if w.n:lower()==name:lower() then return w,i end end
end
-- 0 = free, 1 = this ship's, 2 = another ship's. Goes by the construct id at the
-- end of ShipID, so renaming the ship keeps its locks.
function AwpOwner(w)
  if not w.by then return 0,"" end
  local id=function(s) return s:match("#(%w+)$") or s end
  return id(w.by)==id(ShipID) and 1 or 2,(w.by:gsub("#%w+$",""))
end
-- Nearest point within AwpLockDist metres of the ship
function AwpNear()
  local cp=GetCurrentPos(); local best,bd
  for _,w in ipairs(cp and AwpWPs or {}) do
    local d=CalcDist(cp,ParsePos(w.c))
    if d and d<=AwpLockDist and (not bd or d<bd) then best,bd=w,d end
  end
  return best
end
-- Adds a point, never moves one. posStr nil = where the ship is now.
function AwpAdd(name,posStr)
  if AwpBusy() then return end
  local h
  if not posStr then
    posStr=GetCurrentPosStr()
    if not posStr then SetStatus("No position — core connected?") return end
    local near=AwpNear()
    if near then SetStatus("Not saved: you're already at "..near.n,8) return end
    h=HdgCapture()
  end
  name=name or AutoName("Pad",AwpWPs)
  if AwpFind(name) then SetStatus("Name already used: "..name) return end
  table.insert(AwpWPs,{n=name,c=posStr,h=h})
  AwpSort(); SaveAwp(); SetStatus("Saved: "..name)
end
function AwpSort()   -- by name, with Pad-2 before Pad-10
  local function k(s) return (s:lower():gsub("%d+",function(d) return ("0"):rep(9-#d)..d end)) end
  table.sort(AwpWPs,function(a,b) return k(a.n)<k(b.n) end)
end
function AwpLock(name)
  local w=AwpFind(name); if not w then return end
  local o,who=AwpOwner(w)
  if o==2 then SetStatus(w.n.." is locked by "..who) return end
  w.by=(o==0) and ShipID or nil; w.d=true
  SaveAwp(); SetStatus((o==0 and "Locked to this ship: " or "Unlocked: ")..w.n)
end
function AwpGo(name)
  local w=AwpFind(name); if not w then return end
  NavTarget={t="wp",n=w.n,c=w.c,tab="awp"}
  SaveData(); UpdateWaypoint(); SendAutopilot(w.n,w.c,w.h)
  local o,who=AwpOwner(w)
  SetStatus("Destination: "..w.n..(o==2 and "  (locked by "..who..")" or ""))
end
function AwpIsTarget(w) return NavTarget~=nil and NavTarget.tab=="awp" and NavTarget.c==w.c end
-- For rename and delete: the point, unless another ship has it locked
function AwpMine(name)
  local w,i=AwpFind(name or ""); if not w then SetStatus("Point not found") return end
  local o,who=AwpOwner(w)
  if o==2 then SetStatus(w.n.." is locked by "..who) return end
  return w,i
end
function AwpDelete(name)
  local w,i=AwpMine(name); if not w then return end
  local key="awp:"..w.n
  if DelArmKey~=key or system.getArkTime()>=DelArmUntil then
    DelArmKey=key; DelArmUntil=system.getArkTime()+5
    SetStatus("Click CONFIRM to delete "..w.n,5) return
  end
  DelArmKey=""; DelArmUntil=0
  if AwpIsTarget(w) then ClearWaypoint() end
  if w.b then table.insert(AwpDel,{o=w.b,c=w.c}) end
  table.remove(AwpWPs,i); SaveAwp(); SetStatus("Deleted: "..w.n)
end
function AwpRename(old,new)
  if AwpBusy() then return end
  local w=AwpMine(old); if not w then return end
  local x=AwpFind(new)
  if new=="" or (x and x~=w) then SetStatus("Name already used: "..new) return end
  if AwpIsTarget(w) then NavTarget.n=new; SaveData() end
  w.n=new; w.d=true; AwpSort(); SaveAwp(); SetStatus("Renamed to: "..new)
end
-- ── AWP sync ── one button: this ship's changes go out, the base answers with its
-- whole list. Own channel, so regular ships never hear any of it. Item formats:
-- see the AWP part of base.lua.
function AwpChannel() return (AwpSrc=="" and BaseChannel or AwpSrc).."_AWP" end
function AwpBusy()
  if AwpUntil then SetStatus("Syncing — try again in a moment") end
  return AwpUntil~=nil
end
function AwpSend(tag,t) emitter.send(AwpChannel(),"<"..tag..">"..json.encode(t):gsub('"',"@@@")) end
function AwpChanges()
  local q={}
  for _,d in ipairs(AwpDel) do q[#q+1]={o=d.o,c=d.c,del=1} end
  for _,w in ipairs(AwpWPs) do
    if not w.b or w.d then
      q[#q+1]={n=w.n,c=w.c,h=w.h,o=w.b,by=w.by,lk=AwpOwner(w)==1 and 1 or nil,f=w.f and 1 or nil}
    end
  end
  return q
end
function AwpSync()
  if not emitter or not receiver then SetStatus("Link an emitter and a receiver to sync") return end
  if AwpBusy() then return end
  AwpQ=AwpChanges(); AwpIn=nil
  for i,q in ipairs(AwpQ) do q.s=ShipID; q.i=i end
  AwpUntil=system.getArkTime()+#AwpQ*0.25+15
  UpdateChannels()
  AwpSend("AwpReq",{s=ShipID,p=GetPlayerName(),pid=GetPlayerID(),k=#AwpQ,near=AwpLockDist,id=AwpId})
  AwpNext=1; unit.setTimer("awp_tick",0.25)
  SetStatus("Syncing with the base...",20)
end
function AwpEnd(msg) AwpUntil=nil; AwpIn=nil; AwpQ={}; unit.stopTimer("awp_tick"); SetStatus(msg,8) end
function AwpTick()
  local q=AwpQ[AwpNext or 1]
  if q and AwpUntil then AwpSend("AwpSet",q); AwpNext=AwpNext+1 else unit.stopTimer("awp_tick") end
end
-- An org admin still has to approve this ship's changes: keep them on top of the
-- org's list. They are sent again with each sync until the org has them.
function AwpKeepMine(list)
  local function at(name,c)
    for i,m in ipairs(list) do if name and m.n:lower()==name:lower() then return i end end
    for i,m in ipairs(list) do if m.c==c then return i end end
  end
  for _,w in ipairs(AwpWPs) do
    if not w.b or w.d then
      local i=at(w.b,w.c)
      if i and w.b then w.b=list[i].n; list[i]=w
      elseif not i and not w.b then
        if at(w.n) then w.n=AutoName(w.n:match("^(.-)%-%d+$") or w.n,list) end
        list[#list+1]=w
      end
    end
  end
  for k=#AwpDel,1,-1 do
    local i=at(AwpDel[k].o,AwpDel[k].c)
    if i then table.remove(list,i) else table.remove(AwpDel,k) end
  end
end
function AwpReceive(message)
  local tag,raw=message:match("^<(Awp%a+)>(.*)$")
  local ok,m=pcall(json.decode,((raw or ""):gsub("@@@",'"')))
  if not tag or not ok or type(m)~="table" or not AwpUntil then return end
  local mine=(m.to==ShipID)
  if tag=="AwpCount" then AwpIn=mine and {want=m.k,pend=m.pend or 0} or nil
  elseif tag=="AwpPt" and AwpIn then
    AwpIn[#AwpIn+1]={n=m.n,c=m.c,h=tonumber(m.h),by=m.by,b=m.n}; AwpUntil=system.getArkTime()+15
  elseif tag=="AwpDone" and mine then
    if not AwpIn or #AwpIn~=AwpIn.want then AwpEnd("Sync was incomplete - try again") return end
    local pend=AwpIn.pend
    AwpIn.want=nil; AwpIn.pend=nil
    if pend>0 then AwpKeepMine(AwpIn) else AwpDel={} end
    AwpWPs=AwpIn; AwpSort(); SaveAwp()
    if NavTarget and NavTarget.tab=="awp" then   -- the base may have renamed it
      for _,w in ipairs(AwpWPs) do if w.c==NavTarget.c then NavTarget.n=w.n; SaveData() end end
    end
    AwpEnd("Synced: "..#AwpWPs.." points"..(pend>0 and "  -  "..pend.." of your changes wait for approval" or ""))
  elseif tag=="AwpNew" and mine then   -- a base this ship hasn't synced with (or a new databank): offer it everything
    AwpId=m.id; AwpDel={}
    for _,w in ipairs(AwpWPs) do w.b=nil; w.d=nil end
    SaveAwp(); AwpEnd(""); AwpSync()
  elseif tag=="AwpNo" and mine then AwpEnd("Sync denied - this ship isn't on the base's allow list") end
end
function AwpClick(act,d)
  if act~="awp_go" and act~="awp_page" and AwpBusy() then return end
  if act=="awp_mode" then AwpMode=not AwpMode; AwpEdit=false; ShowSettings=false; SaveAwp(); UpdateChannels(); SetStatus("AWP mode: "..(AwpMode and "ON" or "OFF"))
  elseif act=="awp_go" then AwpGo(d[2])
  elseif act=="awp_lock" then AwpLock(d[2])
  elseif act=="awp_save" then AwpAdd()
  elseif act=="awp_sync" then AwpSync()
  elseif act=="awp_list" then AwpNextList()
  elseif act=="awp_edit" then AwpEdit=not AwpEdit; if PendingAction=="awp_rename" then PendingAction="" end
  elseif act=="awp_del" then AwpDelete(d[2])
  elseif act=="awp_page" then AwpPage=d[2]
  elseif act=="awp_ren" and AwpMine(d[2]) then
    PendingAction="awp_rename"; PendingTarget=d[2]; SetStatus("Type a new name for "..d[2].." in Lua chat",30)
  end
end

function BuildAwpScreen()
  local P,cp=Palette,GetCurrentPos()
  local t={}
  for _,w in ipairs(AwpWPs) do
    local o,who=AwpOwner(w)
    t[#t+1]=string.format("{n=%q,d=%q,o=%d,who=%q,sel=%s,arm=%s}",w.n,FormatDist(CalcDist(cp,ParsePos(w.c))),o,who,
      tostring(AwpIsTarget(w)),tostring(DelArmKey=="awp:"..w.n and system.getArkTime()<DelArmUntil))
  end
  local srcs,src=AwpSources(),""
  for _,x in ipairs(srcs) do if #srcs>1 and x.ch==AwpSrc then src=x.n end end
  local near=AwpNear()
  local no,nw=0,""; if near then no,nw=AwpOwner(near) end
  local nv=NavTarget
  local function c(k) return string.format("{%f,%f,%f}",P[k.."r"],P[k.."g"],P[k.."b"]) end
  return string.format([[
local json=require('dkjson')
local PTS={%s} local Near,NearO,NearW=%q,%d,%q
local Ship,List,Status,Nav,NavD=%q,%q,%q,%q,%q local Edit,Page,Chg=%s,%d,%d
local AC,BG,TX,ST,TI,BN,BS,HF,HS,DF,DS,DT,DM,PH,FT=%s
]],table.concat(t,","),near and near.n or "",no,nw,(ShipID:gsub("#%w+$","")),src,StatusMsg,
    nv and (nv.n..(nv.held and " (saved)" or "")) or "",nv and FormatDist(CalcDist(cp,ParsePos(nv.c))) or "",
    tostring(AwpEdit),AwpPage,AwpUntil and -1 or #AwpChanges(),table.concat({c"a",c"bg",c"tx",c"st",c"ti",c"bnf",c"bns",c"bhf",c"bhs",c"bdf",c"bds",c"bdt",c"dm",c"phd",c"ft"},","))..[[
local W,H=getResolution() local cx,cy=getCursor() local pr=getCursorReleased() local Out=""
local L0=createLayer() local L1=createLayer() local L2=createLayer() local L3=createLayer()
local U=math.max(0.6,math.min(W/1024,H/613))
local function F(s) return loadFont("Montserrat-Light",math.floor(s*U)) end
local f1,f2,f3=F(28),F(20),F(15)
local function fill(l,k,a) setNextFillColor(l,k[1],k[2],k[3],a or 1) end
local function box(l,x,y,w,h,k,s,sw,r) fill(l,k) setNextStrokeColor(l,s[1],s[2],s[3],1) setNextStrokeWidth(l,sw or 1) addBoxRounded(l,x,y,w,h,r or 6) end
local function fit(f,t,w)
  if getTextBounds(f,t)<=w then return t end
  while #t>1 and getTextBounds(f,t.."..")>w do t=t:sub(1,-2) end
  return t..".."
end
local function text(f,t,x,y,k,al,w) if w then t=fit(f,t,w) end fill(L3,k) setNextTextAlign(L3,al or AlignH_Center,AlignV_Middle) addText(L3,f,t,x,y) end
local function over(x,y,w,h) return cx>=x and cx<x+w and cy>=y and cy<y+h end
local function btn(t,x,y,w,h,act,f,on)
  local hv=act and over(x,y,w,h)
  box(L2,x,y,w,h,not act and DF or hv and HF or BN,not act and DS or on and AC or hv and HS or BS,on and 3 or 1)
  text(f or f2,t,x+w/2,y+h/2,act and TX or DT,nil,w-8)
  if hv and pr then Out=json.encode(act) end
end
local function padlock(x,y,s,closed,k)   -- x,y = middle, s = size
  fill(L3,k) addBoxRounded(L3,x-s/2,y,s,s*0.7,2)
  local a,t=s*0.3,y-s*0.5 if not closed then t=t-s*0.15 end
  for _,l in ipairs({{x-a,y,x-a,t},{x-a,t,x+a,t},{x+a,t,x+a,closed and y or t+s*0.3}}) do
    setNextStrokeColor(L3,k[1],k[2],k[3],1) setNextStrokeWidth(L3,math.max(2,s*0.13)) addLine(L3,l[1],l[2],l[3],l[4])
  end
end
fill(L0,BG) addBox(L0,0,0,W,H)
local hh,fh,sh,g=50*U,54*U,28*U,8*U
fill(L1,PH) addBox(L1,0,0,W,hh) fill(L1,FT) addBox(L1,0,H-fh-sh,W,fh+sh)
if List~="" then btn("PADS: "..List.."  >",g,5*U,W*0.4,hh-10*U,{"awp_list"},f3)
else text(f2,Ship,g*1.5,hh/2,AC,AlignH_Left,W*0.42) end
if Nav~="" then text(f2,Nav.."   "..NavD,W-g*1.5,hh/2,TX,AlignH_Right,W*0.5)
else text(f2,"No destination",W-g*1.5,hh/2,TI,AlignH_Right) end
local cols=math.max(1,math.floor(W/(300*U))) local rows=math.max(1,math.floor((H-hh-fh-sh-g)/(112*U)))
local per=cols*rows local pages=math.max(1,math.ceil(#PTS/per)) local pg=math.max(0,math.min(Page,pages-1))
local cw,ch=(W-g*(cols+1))/cols,(H-hh-fh-sh-g*(rows+1))/rows
if #PTS==0 then text(f1,"No points saved yet",W/2,H/2-20*U,TX) text(f2,"Park somewhere and tap SAVE HERE",W/2,H/2+20*U,TI) end
for i=1,per do
  local p=PTS[pg*per+i] if not p then break end
  local x=g+((i-1)%cols)*(cw+g) local y=hh+g+math.floor((i-1)/cols)*(ch+g)
  local lw=62*U local inL=over(x+cw-lw,y,lw,ch) local hv=not Edit and over(x,y,cw,ch)
  box(L1,x,y,cw,ch,hv and not inL and HF or BN,p.sel and AC or hv and HS or BS,p.sel and 3 or 1,8)
  local tw=cw-(Edit and g*3 or lw+g*2)
  text(getTextBounds(f1,p.n)<=tw and f1 or f2,p.n,x+g*1.5,y+ch*(Edit and 0.27 or 0.36),TX,AlignH_Left,tw)
  if Edit then
    local bw,bh,by=(cw-g*3)/2,ch*0.38,y+ch*0.54 local ok=p.o~=2
    btn("RENAME",x+g,by,bw,bh,ok and {"awp_ren",p.n},f3)
    btn(p.arm and "CONFIRM" or "DELETE",x+g*2+bw,by,bw,bh,ok and {"awp_del",p.n},f3,p.arm)
  else
    text(f3,p.d..(p.o==1 and "   YOURS" or p.o==2 and "   "..p.who or ""),x+g*1.5,y+ch*0.72,p.o==0 and TI or TX,AlignH_Left,tw)
    fill(L2,inL and HF or DF) addBoxRounded(L2,x+cw-lw+2,y+3,lw-5,ch-6,6)
    padlock(x+cw-lw/2,y+ch*0.48,24*U,p.o>0,p.o==1 and AC or p.o==2 and ST or DM)
    if hv and pr then Out=json.encode({inL and "awp_lock" or "awp_go",p.n}) end
  end
end
if Status~="" then text(f3,Status,W/2,H-fh-sh/2,ST,nil,W-20)
else text(f3,Edit and "Rename or delete, then tap DONE" or "Tap a point to set your destination, tap its lock to claim it",W/2,H-fh-sh/2,TI,nil,W-20) end
local by,bh=H-fh+4*U,fh-10*U local u=(W-g*8)/100 local x=g
local function foot(t,n,act,on) btn(t,x,by,n*u,bh,act,f3,on) x=x+n*u+g end
if Near=="" then foot("SAVE HERE",28,{"awp_save"})
elseif NearO==0 then foot("LOCK "..Near,28,{"awp_lock",Near},true)
else foot(NearO==1 and "YOUR PAD: "..Near or Near.." - "..NearW,28,false) end
foot(Edit and "DONE" or "EDIT",10,#PTS>0 and {"awp_edit"} or Edit and {"awp_edit"},Edit)
foot("CLEAR",11,Nav~="" and {"clear_nav"})
foot(Chg>0 and "SYNC ("..Chg..")" or "SYNC",14,Chg>=0 and {"awp_sync"})
foot("<",7,pg>0 and {"awp_page",pg-1}) 
foot((pg+1).."/"..pages.." >",13,pg<pages-1 and {"awp_page",pg+1})
foot("SETTINGS",17,{"settings_open"})
setOutput(Out) requestAnimationFrame(2)
]]
end

function BuildScreenScript()
  local here   = GetCurrentPos()
  local allRts = GetTabRoutes()
  local wps    = ListView("wp",GetTabWPs(),here)
  local routes = ListView("rt",allRts,here)
  local ni     = NavTarget
  local nName  = ni and (ni.n..(ni.held and " (saved)" or "")) or ""
  local nDist  = "---"
  local nCoord = ni and ni.c   or ""
  local nType  = ni and ni.t   or ""
  local nStop  = ni and ni.stopIdx   or 0
  local nTotal = ni and ni.stopTotal or 0
  local nTime="---"
  if ni and ni.c then
    local tp=ParsePos(ni.c); local cp=GetCurrentPos()
    if tp and cp then
      local d=CalcDist(cp,tp)
      nDist=FormatDist(d)
      local t=CalcTravelTime(d)
      if t then nTime=FormatTime(t) end
    end
  end

  -- Stops for selected route
  local selRoutePts = {}
  if SelRoute~="" then
    for _,r in ipairs(allRts) do if r.n==SelRoute then selRoutePts=r.pts;break end end
  end

  -- Tab names
  local tabNames={"Personal"}
  for _,o in ipairs(OrgNames) do table.insert(tabNames,o) end
  table.insert(tabNames,"ATLAS")
  local atlasTabIdx=#tabNames-1  -- 0-based index of the ATLAS tab

  -- Build atlas body list (sorted by name)
  local atlasBodies=ListView("atlas",AtlasBodies(),here)
  local listTag=(ListSearch~="" and "  /"..ListSearch:sub(1,10) or "")..(SortNear and "  near" or "")

  -- Build Lua table literals directly — avoids json encode/decode in render script
  local function luaList(list)
    local t={}
    for _,v in ipairs(list) do
      if v.n and v.c then
        local hs=(ParkHeading and tonumber(v.h)) and string.format(",h=%.0f",v.h) or ""
        table.insert(t, string.format("{n=%q,c=%q%s%s}", v.n, v.c, v.lk and ",lk=true" or "", hs))
      elseif type(v)=="string" then
        table.insert(t, string.format("%q", v))
      end
    end
    return "{"..table.concat(t,",").."}"
  end
  local function luaRoute(list)
    local t={}
    for _,r in ipairs(list) do
      local pts={}
      for _,p in ipairs(r.pts or {}) do
        local lbl=p.label or ""
        table.insert(pts, string.format("{c=%q,label=%q}", p.c or "", lbl))
      end
      table.insert(t, string.format("{n=%q,pts={%s}}", r.n, table.concat(pts,",")))
    end
    return "{"..table.concat(t,",").."}"
  end
  local function luaStrList(list)
    local t={}
    for _,s in ipairs(list) do table.insert(t, string.format("%q",s)) end
    return "{"..table.concat(t,",").."}"
  end
  local function luaPtList(list)
    local t={}
    for _,p in ipairs(list) do
      local lbl=p.label or ""
      table.insert(t, string.format("{c=%q,label=%q}", p.c or "", lbl))
    end
    return "{"..table.concat(t,",").."}"
  end

  local wpLit  = luaList(wps)
  local rtLit  = luaRoute(routes)
  local ptLit  = luaPtList(selRoutePts or {})
  local tnLit  = luaStrList(tabNames)
  local atLit  = luaList(atlasBodies)
  local orgChPairs={}
  for _,o in ipairs(OrgNames) do
    local ch=(OrgData[o] and OrgData[o].channel) or ""
    if ch~="" then table.insert(orgChPairs,string.format("{n=%q,ch=%q}",o,ch)) end
  end
  local orgChLit="{"..table.concat(orgChPairs,",").."}"

  local S={}
  local P=Palette
  if not P then error("Palette nil") end

  S[1]=string.format([[
local json=require('dkjson')
local C=32 local SW,SH=getResolution()
-- Theme palette (pre-derived)
local Ar,Ag,Ab=%f,%f,%f local Nr,Ng,Nb=%f,%f,%f
local Bgr,Bgg,Bgb=%f,%f,%f
local Txr,Txg,Txb=%f,%f,%f
local Hdr,Hdg,Hdb=%f,%f,%f
local Str,Stg,Stb=%f,%f,%f
local Lnr,Lng,Lnb=%f,%f,%f
local Rtr,Rtg,Rtb=%f,%f,%f local Rtdr,Rtdg,Rtdb=%f,%f,%f local Rtlr,Rtlg,Rtlb=%f,%f,%f
local BNfr,BNfg,BNfb=%f,%f,%f local BNsr,BNsg,BNsb=%f,%f,%f
local BHfr,BHfg,BHfb=%f,%f,%f local BHsr,BHsg,BHsb=%f,%f,%f
local BDfr,BDfg,BDfb=%f,%f,%f local BDsr,BDsg,BDsb=%f,%f,%f local BDtr,BDtg,BDtb=%f,%f,%f
local SLr,SLg,SLb=%f,%f,%f
local PHr,PHg,PHb=%f,%f,%f local TAr,TAg,TAb=%f,%f,%f local TBr,TBg,TBb=%f,%f,%f
local STr,STg,STb=%f,%f,%f local SHr,SHg,SHb=%f,%f,%f
local FTr,FTg,FTb=%f,%f,%f
local DMr,DMg,DMb=%f,%f,%f local NMr,NMg,NMb=%f,%f,%f local LBr,LBg,LBb=%f,%f,%f local TIr,TIg,TIb=%f,%f,%f
local ScrollWP=%d local ScrollRT=%d
local SelWP=%q local SelRT=%q local SelStop=%d
local nName=%q local nDist=%q local nTime=%q local nCoord=%q local nType=%q
local nStop=%d local nTotal=%d
local StatusMsg=%q
local ActiveTab=%d
local ATLAS_TAB=%d
local ListTag=%q
local WP=%s
local RT=%s
local STOPS=%s
local TABS=%s
local ATLASBODIES=%s
local ORG_CHANNELS=%s
local ShowFirstSync=%s
local AutoFly=%s
local ShowSettings=%s
local ShowHelp=%s
local AwpMode=%s local MarkOn=%s local SortNear=%s local Searching=%s
local PickStops=%s
local DelArmed=%s
local VER=%q local BaseCh=%q local ShipId=%q
]],
    P.ar,P.ag,P.ab, P.nr,P.ng,P.nb,
    P.bgr,P.bgg,P.bgb,
    P.txr,P.txg,P.txb,
    P.hdr,P.hdg,P.hdb,
    P.str,P.stg,P.stb,
    P.lnr,P.lng,P.lnb,
    P.rtr,P.rtg,P.rtb, P.rtdr,P.rtdg,P.rtdb, P.rtlr,P.rtlg,P.rtlb,
    P.bnfr,P.bnfg,P.bnfb, P.bnsr,P.bnsg,P.bnsb,
    P.bhfr,P.bhfg,P.bhfb, P.bhsr,P.bhsg,P.bhsb,
    P.bdfr,P.bdfg,P.bdfb, P.bdsr,P.bdsg,P.bdsb, P.bdtr,P.bdtg,P.bdtb,
    P.slr,P.slg,P.slb,
    P.phdr,P.phdg,P.phdb, P.tabr,P.tabg,P.tabb, P.tbbr,P.tbbg,P.tbbb,
    P.sbtr,P.sbtg,P.sbtb, P.sbhr,P.sbhg,P.sbhb,
    P.ftr,P.ftg,P.ftb,
    P.dmr,P.dmg,P.dmb, P.nmr,P.nmg,P.nmb, P.lbr,P.lbg,P.lbb, P.tir,P.tig,P.tib,
    ScrollWP,ScrollRT,SelWP,SelRoute,SelStop,
    nName,nDist,nTime,nCoord,nType,nStop,nTotal,
    StatusMsg,ActiveTab,atlasTabIdx,listTag,wpLit,rtLit,ptLit,tnLit,atLit,
    orgChLit,tostring(ShowFirstSync),tostring(AutoFly),
    tostring(ShowSettings),tostring(ShowHelp),tostring(AwpMode),tostring(MarkOn or false),tostring(SortNear or false),tostring(ListSearch~=""),tostring(PickStops and SelRoute~=""),tostring(DelArmed()),VERSION,BaseChannel or "",ShipID or "")

  S[2]=[[
local Lbg=createLayer() local Lp=createLayer() local Ll=createLayer()
local Lb=createLayer() local Ls=createLayer() local Lt=createLayer()
local Lh=createLayer() local Lx=createLayer()
local cx,cy=getCursor() local pr=getCursorReleased() local Out=""
local fT=loadFont("Montserrat-Light",18) local fS=loadFont("Montserrat-Light",13)
local fH=loadFont("Montserrat-Light",20) local fB=loadFont("Montserrat-Light",22)
local fM=loadFont("Montserrat-Light",15)
setDefaultFillColor(Lt,Shape_Text,Txr,Txg,Txb,1)
setDefaultFillColor(Lh,Shape_Text,Ar,Ag,Ab,1)
setDefaultFillColor(Ls,Shape_Text,Nr,Ng,Nb,1)
setDefaultFillColor(Lx,Shape_Text,Hdr,Hdg,Hdb,1)
setDefaultStrokeColor(Ll,Shape_Line,Lnr,Lng,Lnb,0.6)
setDefaultStrokeWidth(Ll,Shape_Line,1)
setNextFillColor(Lbg,Bgr,Bgg,Bgb,1) addBox(Lbg,0,0,SW,SH)
-- panel edges
local wpX,wpW=0,352 local rtX,rtW=352,320 local nvX,nvW=672,352
local TAB_Y=32 local TAB_H=24 local CON_Y=56 local CON_H=SH-56-32
local vis=math.floor(CON_H/C)-1

local function PH(x,w,r,g,b) -- panel header bar
  setNextFillColor(Lp,r,g,b,0.88)
  addBox(Lp,x,CON_Y,w,C)
end
local function Row(x,w,i) return CON_Y+C+(i-1)*C end
local function Btn(tx,x,y,w,h,en,f)
  f=f or fT
  local hv=(cx>=x and cx<x+w and cy>=y and cy<y+h)
  if not en then
    setNextFillColor(Lb,BDfr,BDfg,BDfb,0.7) setNextStrokeColor(Lb,BDsr,BDsg,BDsb,0.5)
    setNextStrokeWidth(Lb,1) addBoxRounded(Lb,x,y,w,h,4)
    setNextFillColor(Lt,BDtr,BDtg,BDtb,1) setNextTextAlign(Lt,AlignH_Center,AlignV_Middle)
    addText(Lt,f,tx,x+w/2,y+h/2) return false
  elseif hv then
    setNextFillColor(Lb,BHfr,BHfg,BHfb,1) setNextStrokeColor(Lb,BHsr,BHsg,BHsb,1)
    setNextStrokeWidth(Lb,1) addBoxRounded(Lb,x,y,w,h,4)
    setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,f,tx,x+w/2,y+h/2)
  else
    setNextFillColor(Lb,BNfr,BNfg,BNfb,0.9) setNextStrokeColor(Lb,BNsr,BNsg,BNsb,1)
    setNextStrokeWidth(Lb,1) addBoxRounded(Lb,x,y,w,h,4)
    setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,f,tx,x+w/2,y+h/2)
  end
  return hv and pr
end
-- Scrollbar: arrows step through the list, press or drag on the track to jump.
-- act = "scrollwp"/"scrollrt"; cur/maxS = current and max scroll offset.
local cdn=getCursorDown()
local function SBar(x,y,h,per,total,cur,maxS,act,step,tr,tg,tb,hr,hg,hb)
  local w=12 local aH=18
  local inBar=(cx>=x-6 and cx<x+w+6 and cy>=y and cy<y+h)
  if inBar and pr then Out="" end   -- clicks on the bar never select the row underneath
  local tY0=y+aH+2 local tHt=h-2*(aH+2)
  local thH=math.max(18,tHt*(per/total)) local thY=tY0+(tHt-thH)*(cur/math.max(1,maxS))
  for k=0,1 do
    local ay=(k==0) and y or y+h-aH
    local hv=(cx>=x-6 and cx<x+w+6 and cy>=ay and cy<ay+aH)
    local en=(k==0 and cur>0) or (k==1 and cur<maxS)
    setNextFillColor(Ll,tr,tg,tb,hv and en and 0.9 or 0.45) addBox(Ll,x,ay,w,aH)
    setNextFillColor(Ll,hr,hg,hb,en and 1 or 0.3)
    if k==0 then addTriangle(Ll,x+w/2,ay+5,x+2,ay+aH-5,x+w-2,ay+aH-5)
    else addTriangle(Ll,x+2,ay+5,x+w-2,ay+5,x+w/2,ay+aH-5) end
    if hv and pr and en then Out=json.encode({act,k==0 and -math.min(step,cur) or math.min(step,maxS-cur)}) end
  end
  setNextFillColor(Ll,tr,tg,tb,0.4) addBox(Ll,x,tY0,w,tHt)
  setNextFillColor(Ll,hr,hg,hb,0.85) addBox(Ll,x,thY,w,thH)
  if cdn and cx>=x-6 and cx<x+w+6 and cy>=tY0 and cy<tY0+tHt then
    local f=(cy-tY0-thH/2)/math.max(1,tHt-thH)
    local to=math.floor(math.max(0,math.min(1,f))*maxS+0.5)
    if to~=cur then Out=json.encode({act.."_to",to}) end
  end
end
]]

  S[3]=[[
-- HEADER
setNextFillColor(Lp,PHr,PHg,PHb,1) setNextStrokeColor(Lp,Lnr,Lng,Lnb,0.8)
setNextStrokeWidth(Lp,1) addBox(Lp,0,0,SW,C)
setNextTextAlign(Lx,AlignH_Left,AlignV_Middle) addText(Lx,fB,"◄ NAVIGATOR "..VER.." ►",8,C/2)
if nName~="" then
  local lbl=(nType=="route" and "RT▶" or "WP▶")..nName..(nStop>0 and "  stop "..nStop.."/"..nTotal or "")
  setNextTextAlign(Lh,AlignH_Center,AlignV_Middle) addText(Lh,fH,lbl,SW/2,C/2)
  setNextTextAlign(Lh,AlignH_Right,AlignV_Middle)  addText(Lh,fH,nDist,SW-8,C/2)
else
  setNextFillColor(Lt,DMr,DMg,DMb,1) setNextTextAlign(Lt,AlignH_Center,AlignV_Middle)
  addText(Lt,fT,"No target  —  select an item then click Navigate",SW/2,C/2)
end
addLine(Ll,0,C,SW,C)
]]

  S[4]=[[
-- TAB BAR
setNextFillColor(Lp,TBr,TBg,TBb,0.95) addBox(Lp,0,TAB_Y,SW,TAB_H)
local tw=math.min(140,math.floor(SW/#TABS))
local maxChars=math.max(3,math.floor(tw/7)-1)
for i,tn in ipairs(TABS) do
  local tx=(i-1)*tw local ty=TAB_Y
  local lbl=#tn>maxChars and tn:sub(1,maxChars-1)..".." or tn
  local active=(i-1==ActiveTab)
  if active then
    setNextFillColor(Lp,TAr,TAg,TAb,1) setNextStrokeColor(Lp,Ar,Ag,Ab,0.8)
    setNextStrokeWidth(Lp,1) addBox(Lp,tx,ty,tw,TAB_H)
    setNextTextAlign(Ls,AlignH_Center,AlignV_Middle) addText(Ls,fS,lbl,tx+tw/2,ty+TAB_H/2)
  else
    local hv=(cx>=tx and cx<tx+tw and cy>=ty and cy<ty+TAB_H)
    if hv then
      setNextFillColor(Lp,1,1,1,0.06) addBox(Lp,tx,ty,tw,TAB_H)
    end
    setNextFillColor(Lt,TIr,TIg,TIb,1) setNextTextAlign(Lt,AlignH_Center,AlignV_Middle)
    addText(Lt,fS,lbl,tx+tw/2,ty+TAB_H/2)
    if hv and pr then Out=json.encode({"tab",i-1}) end
  end
end
addLine(Ll,0,TAB_Y+TAB_H,SW,TAB_Y+TAB_H)
-- panel dividers
addLine(Ll,wpX+wpW,ActiveTab==ATLAS_TAB and CON_Y+C or CON_Y,wpX+wpW,SH-32)
addLine(Ll,rtX+rtW,CON_Y,rtX+rtW,SH-32)
]]

  S[5]=[[
-- WAYPOINTS / ATLAS PANEL
if ActiveTab==ATLAS_TAB then
  -- ATLAS VIEW: spans the waypoint AND route panels as two columns (atlas has no routes)
  local axW=wpW+rtW
  PH(wpX,axW,PHr,PHg,PHb)
  setNextTextAlign(Ls,AlignH_Center,AlignV_Middle)
  local atlasHdr="ATLAS ["..#ATLASBODIES.."]"..ListTag
  addText(Ls,fH,atlasHdr,wpX+axW/2,CON_Y+C/2)
  addLine(Ll,wpX,CON_Y+C,wpX+axW,CON_Y+C)
  local per=vis*2
  local maxSA=math.max(0,#ATLASBODIES-per) local sCA=math.max(0,math.min(ScrollWP,maxSA))
  local cols={{x=wpX,w=wpW},{x=rtX,w=rtW-12}}
  for k=0,per-1 do
    local idx=k+1+sCA if idx>#ATLASBODIES then break end
    local col=cols[math.floor(k/vis)+1] local i=(k%vis)+1
    local x,w=col.x,col.w
    local b=ATLASBODIES[idx] local ry=Row(x,w,i)
    local sel=(b.n==SelWP) local hv=(cx>=x and cx<x+w and cy>=ry and cy<ry+C)
    if sel then
      setNextFillColor(Lp,SLr,SLg,SLb,0.28) setNextStrokeColor(Lp,Ar,Ag,Ab,0.9)
      setNextStrokeWidth(Lp,1) addBox(Lp,x,ry,w,C)
    elseif hv then setNextFillColor(Lp,1,1,1,0.04) addBox(Lp,x,ry,w,C) end
    setNextFillColor(Lt,NMr,NMg,NMb,1) setNextTextAlign(Lt,AlignH_Right,AlignV_Middle)
    addText(Lt,fS,idx..".",x+34,ry+C/2)
    local L=(sel or hv) and Ls or Lt
    if sel then setNextFillColor(Ls,Nr,Ng,Nb,1) end
    setNextTextAlign(L,AlignH_Left,AlignV_Middle) addText(L,fT,b.n,x+38,ry+C/2)
    setNextStrokeColor(Ll,Lnr,Lng,Lnb,0.20) addLine(Ll,x,ry+C,x+w,ry+C)
    if hv and pr then Out=json.encode({"selwp",b.n}) end
  end
  if #ATLASBODIES>per then
    SBar(rtX+rtW-12,CON_Y+C+2,vis*C-4,per,#ATLASBODIES,sCA,maxSA,"scrollwp",vis,STr,STg,STb,SHr,SHg,SHb)
  end
else
  -- WAYPOINTS VIEW
  PH(wpX,wpW,PHr,PHg,PHb)
  if PickStops then
    setNextFillColor(Lp,Ar*0.35,Ag*0.35,Ab*0.35,0.9) addBox(Lp,wpX,CON_Y,wpW,C)
    setNextTextAlign(Lh,AlignH_Center,AlignV_Middle)
    addText(Lh,fT,"CLICK WPs TO ADD AS STOPS",wpX+wpW/2,CON_Y+C/2)
  else
    setNextTextAlign(Lx,AlignH_Center,AlignV_Middle)
    addText(Lx,fH,"WAYPOINTS ["..#WP.."]"..ListTag,wpX+wpW/2,CON_Y+C/2)
  end
  addLine(Ll,wpX,CON_Y+C,wpX+wpW,CON_Y+C)
  local maxSW=math.max(0,#WP-vis+1) local sCW=math.max(0,math.min(ScrollWP,maxSW))
  for i=1,vis do
    local idx=i+sCW if idx>#WP then break end
    local wp=WP[idx] local ry=Row(wpX,wpW,i)
    local sel=(wp.n==SelWP) local hv=(cx>=wpX and cx<wpX+wpW and cy>=ry and cy<ry+C)
    if sel then
      setNextFillColor(Lp,SLr,SLg,SLb,0.28) setNextStrokeColor(Lp,Ar,Ag,Ab,0.9)
      setNextStrokeWidth(Lp,1) addBox(Lp,wpX,ry,wpW,C)
    elseif hv then setNextFillColor(Lp,1,1,1,0.04) addBox(Lp,wpX,ry,wpW,C) end
    setNextFillColor(Lt,NMr,NMg,NMb,1) setNextTextAlign(Lt,AlignH_Right,AlignV_Middle)
    addText(Lt,fS,idx..".",wpX+28,ry+C/2)
    local L=(sel or hv) and Ls or Lt
    if sel then setNextFillColor(Ls,Nr,Ng,Nb,1) end
    local lkW=20 local lkX=wpX+wpW-lkW-4
    setNextTextAlign(L,AlignH_Left,AlignV_Middle) addText(L,fT,wp.n,wpX+32,ry+C/2)
    if wp.lk then
      setNextFillColor(Lh,Ar,Ag,Ab,0.9) setNextTextAlign(Lh,AlignH_Center,AlignV_Middle)
      addText(Lh,fS,"LK",lkX+lkW/2,ry+C/2)
    elseif hv and not PickStops then
      setNextFillColor(Lh,Ar,Ag,Ab,0.3) setNextTextAlign(Lh,AlignH_Center,AlignV_Middle)
      addText(Lh,fS,"LK",lkX+lkW/2,ry+C/2)
    end
    if wp.h then
      setNextFillColor(Lh,Ar,Ag,Ab,0.75) setNextTextAlign(Lh,AlignH_Right,AlignV_Middle)
      addText(Lh,fS,"\u{2191} "..wp.h.."\u{00B0}",lkX-4,ry+C/2)
    end
    setNextStrokeColor(Ll,Lnr,Lng,Lnb,0.20) addLine(Ll,wpX,ry+C,wpX+wpW,ry+C)
    if hv and pr then
      if PickStops then Out=json.encode({"pickstop",wp.n})
      elseif cx>=lkX and cx<lkX+lkW then
        Out=json.encode({wp.lk and "unlock_wp" or "lock_wp", wp.n})
      else Out=json.encode({"selwp",wp.n}) end
    end
  end
  if #WP>vis then
    SBar(wpX+wpW-12,CON_Y+C+2,vis*C-4,vis,#WP,sCW,maxSW,"scrollwp",1,STr,STg,STb,SHr,SHg,SHb)
  end
end
]]

  S[6]=[[
-- ROUTE / STOPS PANEL (hidden on the ATLAS tab: the atlas list uses this space)
if ActiveTab==ATLAS_TAB then
elseif SelStop>0 and SelRT~="" then
  -- STOP LIST VIEW: title bar stays "ROUTES" (click to go back), route name on the row below
  PH(rtX,rtW,Rtdr,Rtdg,Rtdb)
  local hdrHv=(cx>=rtX and cx<rtX+rtW and cy>=CON_Y and cy<CON_Y+C)
  if hdrHv then setNextFillColor(Lp,1,1,1,0.12) addBox(Lp,rtX,CON_Y,rtW,C) end
  setNextFillColor(Lh,Rtr,Rtg,Rtb,1) setNextTextAlign(Lh,AlignH_Center,AlignV_Middle)
  addText(Lh,fH,"ROUTES ["..#RT.."]"..ListTag,rtX+rtW/2,CON_Y+C/2)
  setNextFillColor(Lh,Rtr,Rtg,Rtb,hdrHv and 1 or 0.7) setNextTextAlign(Lh,AlignH_Left,AlignV_Middle)
  addText(Lh,fT,"<",rtX+10,CON_Y+C/2)
  addLine(Ll,rtX,CON_Y+C,rtX+rtW,CON_Y+C)
  if hdrHv and pr then Out=json.encode({"closestops"}) end
  -- route name row
  local nmY=CON_Y+C
  setNextFillColor(Lp,Rtdr,Rtdg,Rtdb,0.22) addBox(Lp,rtX,nmY,rtW,C)
  setNextFillColor(Ls,Rtlr,Rtlg,Rtlb,1) setNextTextAlign(Ls,AlignH_Left,AlignV_Middle)
  addText(Ls,fT,SelRT,rtX+8,nmY+C/2)
  setNextFillColor(Lt,Rtdr,Rtdg,Rtdb,1) setNextTextAlign(Lt,AlignH_Right,AlignV_Middle)
  addText(Lt,fS,#STOPS.." stops",rtX+rtW-8,nmY+C/2)
  addLine(Ll,rtX,nmY+C,rtX+rtW,nmY+C)
  local svis=vis-1
  local maxSR=math.max(0,#STOPS-svis+1) local sCR=math.max(0,math.min(ScrollRT,maxSR))
  for i=1,svis do
    local idx=i+sCR if idx>#STOPS then break end
    local st=STOPS[idx] local ry=Row(rtX,rtW,i)+C
    local sel=(SelStop==idx) local hv=(cx>=rtX and cx<rtX+rtW and cy>=ry and cy<ry+C)
    if sel then
      setNextFillColor(Lp,SLr,SLg,SLb,0.28) setNextStrokeColor(Lp,Ar,Ag,Ab,0.9)
      setNextStrokeWidth(Lp,1) addBox(Lp,rtX,ry,rtW,C)
    elseif hv then setNextFillColor(Lp,1,1,1,0.04) addBox(Lp,rtX,ry,rtW,C) end
    setNextFillColor(Lt,NMr,NMg,NMb,1) setNextTextAlign(Lt,AlignH_Right,AlignV_Middle)
    addText(Lt,fS,idx..".",rtX+24,ry+C/2)
    local lbl=st.label or st.c:sub(1,26)
    local L=(sel or hv) and Ls or Lt
    if sel then setNextFillColor(Ls,Nr,Ng,Nb,1) end
    setNextTextAlign(L,AlignH_Left,AlignV_Middle) addText(L,fT,lbl,rtX+28,ry+C/2)
    setNextStrokeColor(Ll,Lnr,Lng,Lnb,0.20) addLine(Ll,rtX,ry+C,rtX+rtW,ry+C)
    if hv and pr then Out=json.encode({"selstop",idx}) end
  end
  if #STOPS>svis then
    SBar(rtX+rtW-12,CON_Y+C*2+2,svis*C-4,svis,#STOPS,sCR,maxSR,"scrollrt",1,STr,STg,STb,SHr,SHg,SHb)
  end
else
  -- ROUTE LIST VIEW
  PH(rtX,rtW,Rtdr,Rtdg,Rtdb)
  setNextFillColor(Lh,Rtr,Rtg,Rtb,1) setNextTextAlign(Lh,AlignH_Center,AlignV_Middle)
  addText(Lh,fH,"ROUTES ["..#RT.."]"..ListTag,rtX+rtW/2,CON_Y+C/2)
  addLine(Ll,rtX,CON_Y+C,rtX+rtW,CON_Y+C)
  local maxSR=math.max(0,#RT-vis+1) local sCR=math.max(0,math.min(ScrollRT,maxSR))
  for i=1,vis do
    local idx=i+sCR if idx>#RT then break end
    local r=RT[idx] local ry=Row(rtX,rtW,i)
    local sel=(r.n==SelRT) local hv=(cx>=rtX and cx<rtX+rtW and cy>=ry and cy<ry+C)
    if sel then
      setNextFillColor(Lp,Rtdr,Rtdg,Rtdb,0.22) setNextStrokeColor(Lp,Rtr,Rtg,Rtb,0.9)
      setNextStrokeWidth(Lp,1) addBox(Lp,rtX,ry,rtW,C)
    elseif hv then setNextFillColor(Lp,1,1,1,0.04) addBox(Lp,rtX,ry,rtW,C) end
    local L=(sel or hv) and Ls or Lt
    if sel then setNextFillColor(Ls,Rtlr,Rtlg,Rtlb,1) end
    setNextTextAlign(L,AlignH_Left,AlignV_Middle) addText(L,fT,r.n,rtX+8,ry+C/2)
    local npts=#(r.pts or {})
    setNextFillColor(Lt,Rtdr,Rtdg,Rtdb,1) setNextTextAlign(Lt,AlignH_Right,AlignV_Middle)
    addText(Lt,fS,npts.." ▶",rtX+rtW-6,ry+C/2)
    setNextStrokeColor(Ll,Lnr,Lng,Lnb,0.20) addLine(Ll,rtX,ry+C,rtX+rtW,ry+C)
    if hv and pr then Out=json.encode({"selrt",r.n}) end
  end
  if #RT>vis then
    SBar(rtX+rtW-12,CON_Y+C+2,vis*C-4,vis,#RT,sCR,maxSR,"scrollrt",1,Rtdr,Rtdg,Rtdb,Rtlr,Rtlg,Rtlb)
  end
end
]]

  S[7]=[[
if ShowHelp then
-- HELP PANEL (replaces the nav panel while open). Lines starting with # are headings.
PH(nvX,nvW,PHr,PHg,PHb)
setNextFillColor(Lh,Ar,Ag,Ab,1) setNextTextAlign(Lh,AlignH_Center,AlignV_Middle)
addText(Lh,fH,"HELP",nvX+nvW/2,CON_Y+C/2)
addLine(Ll,nvX,CON_Y+C,nvX+nvW,CON_Y+C)
local HELP={
"#ON-SCREEN BUTTONS",
"MARK WP  save where you are as a waypoint",
"ADD STOP  click waypoints in order, then DONE",
"NAV WP / NAV ROUTE  set your destination",
"NEXT STOP  go to the next stop on a route",
"AUTO FLY  advance route stops automatically",
"SETTINGS  sync, push, org sync, theme, markers",
"LOCK  locked WPs aren't pushed, overwritten or",
"     deleted (or click LK at the end of a WP row)",
"DEL  delete the selected WP, route or stop:",
"     click once, then CONFIRM within 5 seconds",
"#CHAT COMMANDS (Lua chat)",
"nhelp  full command list in the console",
"add NAME  save your position as a waypoint",
"rename NAME  rename the selected item",
"addstop A; B; C  add stops to the route",
"sync / push  share waypoints with your base",
"#STARTED BY A SWITCH?",
"Chat commands still work, but the console",
"won't show what this board prints, such as",
"nhelp, list or status. Start the board by",
"hand to see those. PRINT COORDS still works",
"if your flight script relays it."}
local hy=CON_Y+C+8
for _,l in ipairs(HELP) do
  if l:sub(1,1)=="#" then
    hy=hy+4
    setNextFillColor(Lh,Ar,Ag,Ab,1) setNextTextAlign(Lh,AlignH_Left,AlignV_Top)
    addText(Lh,fS,l:sub(2),nvX+6,hy) hy=hy+17
  else
    setNextFillColor(Lt,Txr,Txg,Txb,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
    addText(Lt,fS,l,nvX+6,hy) hy=hy+15
  end
end
if Btn("BACK",nvX+5,SH-32-30,nvW-10,26,true) then Out=json.encode({"help_close"}) end
elseif ShowSettings then
-- SETTINGS PANEL (replaces the nav panel while open)
PH(nvX,nvW,PHr,PHg,PHb)
setNextFillColor(Lh,Ar,Ag,Ab,1) setNextTextAlign(Lh,AlignH_Center,AlignV_Middle)
addText(Lh,fH,"SETTINGS",nvX+nvW/2,CON_Y+C/2)
addLine(Ll,nvX,CON_Y+C,nvX+nvW,CON_Y+C)
local isOrgTab=(ActiveTab>0 and ActiveTab~=ATLAS_TAB)
local orgName=isOrgTab and TABS[ActiveTab+1] or ""
local orgCh=""
for _,o in ipairs(ORG_CHANNELS) do if o.n==orgName then orgCh=o.ch end end
local sy=CON_Y+C+8
local function SR(lbl,val)
  setNextFillColor(Lt,LBr,LBg,LBb,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
  addText(Lt,fS,lbl,nvX+6,sy)
  setNextFillColor(Lt,Txr,Txg,Txb,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
  addText(Lt,fT,val,nvX+6,sy+14) sy=sy+C+4
end
SR("VERSION",VER)
SR("SHIP ID",ShipId~="" and ShipId or "---")
SR("BASE CHANNEL",BaseCh~="" and BaseCh or "---")
SR("ORG CHANNEL",isOrgTab and (orgCh~="" and orgCh or "not set - use First Org Sync") or "select an org tab")
local bX=nvX+5 local bW=nvW-10 local bH=26 local bG=4
local by=SH-32-(bH+bG)*10-4
if Btn("SYNC FROM BASE",bX,by,bW,bH,true)     then Out=json.encode({"sync","base"}) end by=by+bH+bG
if Btn("PUSH TO BASE",bX,by,bW,bH,true)       then Out=json.encode({"push","base"}) end by=by+bH+bG
if Btn("SYNC FROM ORG",bX,by,bW,bH,isOrgTab)  then Out=json.encode({"sync","org"})  end by=by+bH+bG
if Btn("PUSH TO ORG",bX,by,bW,bH,isOrgTab)    then Out=json.encode({"push","org"})  end by=by+bH+bG
if Btn("FIRST ORG SYNC",bX,by,bW,bH,true)     then Out=json.encode({"firstsync_hint"}) end by=by+bH+bG
if Btn("THEME",bX,by,bW,bH,true)              then Out=json.encode({"open_theme"}) end by=by+bH+bG
if Btn(MarkOn and "WORLD MARKERS: ON" or "WORLD MARKERS: OFF",bX,by,bW,bH,true) then Out=json.encode({MarkOn and "markers_off" or "markers_on"}) end by=by+bH+bG
if Btn(AwpMode and "AWP MODE: ON" or "AWP MODE: OFF",bX,by,bW,bH,true) then Out=json.encode({"awp_mode"}) end by=by+bH+bG
local hB=(bW-bG)/2
if Btn(Searching and "CLEAR SEARCH" or "SEARCH",bX,by,hB,bH,true) then Out=json.encode({Searching and "search_clear" or "search_ask"}) end
if Btn(SortNear and "SORT: NEAREST" or "SORT: BY NAME",bX+hB+bG,by,hB,bH,true) then Out=json.encode({SortNear and "sort_name" or "sort_near"}) end by=by+bH+bG
if Btn("HELP",bX,by,hB,bH,true)               then Out=json.encode({"help_open"}) end
if Btn("BACK",bX+hB+bG,by,hB,bH,true)         then Out=json.encode({"settings_close"}) end
else
-- NAV PANEL
PH(nvX,nvW,PHr,PHg,PHb)
setNextFillColor(Lh,Ar,Ag,Ab,1) setNextTextAlign(Lh,AlignH_Center,AlignV_Middle)
addText(Lh,fH,"NAVIGATION",nvX+nvW/2,CON_Y+C/2)
addLine(Ll,nvX,CON_Y+C,nvX+nvW,CON_Y+C)
-- info rows
local ny=CON_Y+C+8
local function NR(lbl,val)
  setNextFillColor(Lt,LBr,LBg,LBb,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
  addText(Lt,fS,lbl,nvX+6,ny)
  setNextFillColor(Lt,Txr,Txg,Txb,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
  addText(Lt,fT,val,nvX+6,ny+14); ny=ny+C+4
end
if nName~="" then
  NR("TARGET ["..(nType=="route" and "ROUTE" or "WP").."]", nName)
  NR("DISTANCE", nDist.."   ▸ "..nTime)
  if nStop>0 then NR("ROUTE STOP", nStop.." / "..nTotal) end
  setNextFillColor(Lt,LBr,LBg,LBb,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
  addText(Lt,fS,"COORDS",nvX+6,ny); ny=ny+13
  local c1=nCoord:sub(1,28) local c2=nCoord:sub(29)
  setNextFillColor(Lt,Txr*0.8,Txg*0.8,Txb*0.8,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
  addText(Lt,fS,c1,nvX+6,ny); ny=ny+13
  if c2~="" then setNextFillColor(Lt,Txr*0.8,Txg*0.8,Txb*0.8,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top) addText(Lt,fS,c2,nvX+6,ny) end
else
  setNextFillColor(Lt,DMr,DMg,DMb,1) setNextTextAlign(Lt,AlignH_Center,AlignV_Middle)
  addText(Lt,fT,"No target",nvX+nvW/2,CON_Y+C*3)
  setNextFillColor(Lt,DMr*0.7,DMg*0.7,DMb*0.7,1) setNextTextAlign(Lt,AlignH_Center,AlignV_Middle)
  addText(Lt,fS,"Select WP or Route",nvX+nvW/2,CON_Y+C*4)
end
-- Buttons: two columns of half-width buttons, anchored above the footer
local bX=nvX+5 local bW=nvW-10 local bH=26 local bG=4
local hW=math.floor((bW-bG)/2) local bX2=bX+hW+bG
local by=SH-32-(bH+bG)*7-4
local hasSelItem=(SelWP~="" or SelRT~="")
local hasCoordTarget=(SelWP~="" or (SelRT~="" and SelStop>0))
local function Pair(l1,e1,a1,l2,e2,a2)
  if l1 and Btn(l1,bX,by,hW,bH,e1,fM) then Out=json.encode(a1) end
  if l2 and Btn(l2,bX2,by,hW,bH,e2,fM) then Out=json.encode(a2) end
  by=by+bH+bG
end
Pair("MARK WP",true,{"mark_wp"}, "MARK STOP",SelRT~="",{"mark_stop"})
Pair("NEW ROUTE",true,{"newroute"}, PickStops and "DONE ADDING" or "ADD STOP",SelRT~="",{PickStops and "addstop_done" or "addstop"})
Pair("RENAME",hasSelItem,{"rename"}, "SET COORDS",hasCoordTarget,{"setcoords"})
do local selLk=false
  for _,w in ipairs(WP) do if w.n==SelWP then selLk=w.lk and true or false break end end
  local onAtlas=(ActiveTab==ATLAS_TAB)
  local delLbl=(SelWP~="" and "DEL WP") or (SelRT~="" and SelStop>0 and "DEL STOP") or (SelRT~="" and "DEL ROUTE") or "DELETE"
  if DelArmed then delLbl="CONFIRM" end
  Pair(selLk and "UNLOCK" or "LOCK",SelWP~="" and not onAtlas,{selLk and "unlock_wp" or "lock_wp",SelWP},
       delLbl,hasSelItem and not onAtlas,{"del_sel"})
end
if ActiveTab==ATLAS_TAB then
  if Btn("NAVIGATE TO BODY",bX,by,bW,bH,SelWP~="",fM) then Out=json.encode({"nav_atlas",SelWP}) end by=by+bH+bG
else
  Pair("NAV WP",SelWP~="",{"nav_wp",SelWP}, "NAV ROUTE",SelRT~="",{"nav_rt",SelRT})
end
if Btn("NEXT STOP",bX,by,hW,bH,nType=="route",fM) then Out=json.encode({"next_stop"}) end
do local afLabel=AutoFly and "AUTO FLY: ON" or "AUTO FLY: OFF"
  local x=bX2 local hv=(cx>=x and cx<x+hW and cy>=by and cy<by+bH)
  if AutoFly then
    setNextFillColor(Lb,Ar*0.35,Ag*0.35,Ab*0.35,0.9) setNextStrokeColor(Lb,Ar,Ag,Ab,1)
    setNextStrokeWidth(Lb,2) addBoxRounded(Lb,x,by,hW,bH,4)
    setNextTextAlign(Lh,AlignH_Center,AlignV_Middle) addText(Lh,fM,afLabel,x+hW/2,by+bH/2)
  else
    setNextFillColor(Lb,hv and BHfr or BNfr,hv and BHfg or BNfg,hv and BHfb or BNfb,hv and 1 or 0.9)
    setNextStrokeColor(Lb,hv and BHsr or BNsr,hv and BHsg or BNsg,hv and BHsb or BNsb,1)
    setNextStrokeWidth(Lb,1) addBoxRounded(Lb,x,by,hW,bH,4)
    setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fM,afLabel,x+hW/2,by+bH/2)
  end
  if hv and pr then Out=json.encode({AutoFly and "autofly_off" or "autofly_on"}) end
end by=by+bH+bG
Pair("CLEAR NAV",nName~="",{"clear_nav"}, "PRINT COORDS",SelWP~="",{"print_coords",SelWP})
end -- ShowSettings
]]

  S[8]=[[
-- FOOTER
addLine(Ll,0,SH-32,SW,SH-32)
setNextFillColor(Lp,FTr,FTg,FTb,0.95) addBox(Lp,0,SH-32,SW,32)
-- [SETTINGS] toggle in footer
local thX=SW-92 local thW=84 local thY=SH-28 local thH=22
local thHv=(cx>=thX and cx<thX+thW and cy>=thY and cy<thY+thH)
if thHv then
  setNextFillColor(Lb,BHfr,BHfg,BHfb,0.8) setNextStrokeColor(Lb,BHsr,BHsg,BHsb,0.8)
else
  setNextFillColor(Lb,BNfr,BNfg,BNfb,0.6) setNextStrokeColor(Lb,BNsr,BNsg,BNsb,0.6)
end
setNextStrokeWidth(Lb,1) addBoxRounded(Lb,thX,thY,thW,thH,3)
local panelOpen=ShowSettings or ShowHelp
setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fS,panelOpen and "CLOSE" or "SETTINGS",thX+thW/2,thY+thH/2)
if thHv and pr then Out=json.encode({panelOpen and "settings_close" or "settings_open"}) end
-- Status / hint text
if StatusMsg~="" then
  setNextFillColor(Lt,Str,Stg,Stb,1) setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fT,StatusMsg,SW/2-40,SH-16)
else
  setNextFillColor(Lt,DMr,DMg,DMb,1) setNextTextAlign(Lt,AlignH_Center,AlignV_Middle)
  if SelWP~="" or SelRT~="" then
    addText(Lt,fS,"Selected: "..(SelWP~="" and "WP ["..SelWP.."]" or "Route ["..SelRT.."]").."  |  chat: rename / setpos / del / addstop / delstop N",SW/2-40,SH-16)
  else
    addText(Lt,fS,"Click WP or Route to select  |  chat: nhelp  |  Mark WP Here to save position",SW/2-40,SH-16)
  end
end
setOutput(Out) requestAnimationFrame(2)
]]
  return table.concat(S)
end

-- ── Color Picker Screen ─────────────────────────────────────
function BuildPickerScript()
  if not ThemeSlots then ThemeSlots=DefaultShipTheme() end
  if not Palette then Palette=DeriveTheme(ThemeSlots) end
  local P=Palette
  local slots=ThemeSlots
  local elem=PickerElem or 1
  local cur=slots[elem] or {h=0,s=0,v=0}
  local cr,cg,cb=HSV2RGB(cur.h,cur.s,cur.v)
  local profName=GetActiveProfileName()
  local profNames=GetThemeProfiles()

  -- Build element color swatches as Lua table literal (live/unsaved)
  local swatches={}
  for i=1,8 do
    local s=slots[i] or {h=0,s=0,v=0}
    local r,g,b=HSV2RGB(s.h,s.s,s.v)
    table.insert(swatches,string.format("{%.3f,%.3f,%.3f}",r,g,b))
  end
  local swLit="{"..table.concat(swatches,",").."}"

  -- Build saved swatches from databank (what's actually stored)
  local savedSlots=nil
  if databank then
    local sn=GetActiveProfileName()
    local sr=databank.getStringValue("theme_p_"..sn)
    if sr and sr~="" then
      local ok,sd=pcall(json.decode,sr)
      if ok and type(sd)=="table" and #sd>=8 then savedSlots=sd end
    end
  end
  if not savedSlots then savedSlots=slots end
  local savedSwatches={}
  for i=1,8 do
    local s=savedSlots[i] or {h=0,s=0,v=0}
    local r,g,b=HSV2RGB(s.h,s.s,s.v)
    table.insert(savedSwatches,string.format("{%.3f,%.3f,%.3f}",r,g,b))
  end
  local savedSwLit="{"..table.concat(savedSwatches,",").."}"

  -- Element labels
  local lblLit="{"
  for i,l in ipairs(THEME_SLOT_LABELS) do
    if i>1 then lblLit=lblLit.."," end
    lblLit=lblLit..string.format("%q",l)
  end
  lblLit=lblLit.."}"

  -- Profile names
  local pnLit="{"
  for i,n in ipairs(profNames) do
    if i>1 then pnLit=pnLit.."," end
    pnLit=pnLit..string.format("%q",n)
  end
  pnLit=pnLit.."}"

  local S={}
  S[1]=string.format([[
local json=require('dkjson')
local SW,SH=getResolution()
local cx,cy=getCursor() local pr=getCursorReleased() local Out=""
local Bgr,Bgg,Bgb=%f,%f,%f
local Txr,Txg,Txb=%f,%f,%f
local Hdr,Hdg,Hdb=%f,%f,%f
local PHr,PHg,PHb=%f,%f,%f
local Lnr,Lng,Lnb=%f,%f,%f
local BNfr,BNfg,BNfb=%f,%f,%f local BNsr,BNsg,BNsb=%f,%f,%f
local BHfr,BHfg,BHfb=%f,%f,%f local BHsr,BHsg,BHsb=%f,%f,%f
local BDfr,BDfg,BDfb=%f,%f,%f local BDsr,BDsg,BDsb=%f,%f,%f local BDtr,BDtg,BDtb=%f,%f,%f
local FTr,FTg,FTb=%f,%f,%f
local Ar,Ag,Ab=%f,%f,%f local Nr,Ng,Nb=%f,%f,%f
local SelElem=%d
local CurH,CurS,CurV=%f,%f,%f
local CurR,CurG,CurB=%f,%f,%f
local ProfName=%q
local LABELS=%s
local SWATCHES=%s
local SAVED_SWATCHES=%s
local PROFILES=%s
]],
    P.bgr,P.bgg,P.bgb, P.txr,P.txg,P.txb, P.hdr,P.hdg,P.hdb,
    P.phdr,P.phdg,P.phdb, P.lnr,P.lng,P.lnb,
    P.bnfr,P.bnfg,P.bnfb, P.bnsr,P.bnsg,P.bnsb,
    P.bhfr,P.bhfg,P.bhfb, P.bhsr,P.bhsg,P.bhsb,
    P.bdfr,P.bdfg,P.bdfb, P.bdsr,P.bdsg,P.bdsb, P.bdtr,P.bdtg,P.bdtb,
    P.ftr,P.ftg,P.ftb,
    P.ar,P.ag,P.ab, P.nr,P.ng,P.nb,
    elem, cur.h,cur.s,cur.v, cr,cg,cb,
    profName, lblLit, swLit, savedSwLit, pnLit)

  S[2]=[[
-- Layers & fonts
local Lbg=createLayer() local Lp=createLayer() local Ll=createLayer()
local Lb=createLayer() local Lc=createLayer() local Lt=createLayer()
local Lh=createLayer() local Lx=createLayer()
local fT=loadFont("Montserrat-Light",18) local fS=loadFont("Montserrat-Light",13)
local fH=loadFont("Montserrat-Light",20) local fB=loadFont("Montserrat-Light",22)
setDefaultFillColor(Lt,Shape_Text,Txr,Txg,Txb,1)
setDefaultFillColor(Lh,Shape_Text,Ar,Ag,Ab,1)
setDefaultFillColor(Lx,Shape_Text,Hdr,Hdg,Hdb,1)
setDefaultStrokeColor(Ll,Shape_Line,Lnr,Lng,Lnb,0.6)
setDefaultStrokeWidth(Ll,Shape_Line,1)

-- Background
setNextFillColor(Lbg,Bgr,Bgg,Bgb,1) addBox(Lbg,0,0,SW,SH)

-- HSV to RGB (local to render script)
local function h2r(h,s,v)
  h=h%360 local c=v*s local x=c*(1-math.abs((h/60)%2-1)) local m=v-c
  local r,g,b
  if     h<60  then r,g,b=c,x,0 elseif h<120 then r,g,b=x,c,0
  elseif h<180 then r,g,b=0,c,x elseif h<240 then r,g,b=0,x,c
  elseif h<300 then r,g,b=x,0,c else r,g,b=c,0,x end
  return r+m,g+m,b+m
end

-- Button helper
local function Btn(tx,x,y,w,h,en)
  local hv=(cx>=x and cx<x+w and cy>=y and cy<y+h)
  if not en then
    setNextFillColor(Lb,BDfr,BDfg,BDfb,0.7) setNextStrokeColor(Lb,BDsr,BDsg,BDsb,0.5)
    setNextStrokeWidth(Lb,1) addBoxRounded(Lb,x,y,w,h,4)
    setNextFillColor(Lt,BDtr,BDtg,BDtb,1) setNextTextAlign(Lt,AlignH_Center,AlignV_Middle)
    addText(Lt,fT,tx,x+w/2,y+h/2) return false
  elseif hv then
    setNextFillColor(Lb,BHfr,BHfg,BHfb,1) setNextStrokeColor(Lb,BHsr,BHsg,BHsb,1)
    setNextStrokeWidth(Lb,1) addBoxRounded(Lb,x,y,w,h,4)
    setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fT,tx,x+w/2,y+h/2)
  else
    setNextFillColor(Lb,BNfr,BNfg,BNfb,0.9) setNextStrokeColor(Lb,BNsr,BNsg,BNsb,1)
    setNextStrokeWidth(Lb,1) addBoxRounded(Lb,x,y,w,h,4)
    setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fT,tx,x+w/2,y+h/2)
  end
  return hv and pr
end
]]

  S[3]=[[
-- ═══ HEADER ═══
setNextFillColor(Lp,PHr,PHg,PHb,1) setNextStrokeColor(Lp,Lnr,Lng,Lnb,0.8)
setNextStrokeWidth(Lp,1) addBox(Lp,0,0,SW,32)
-- Close button
local clX,clW=4,70
local clHv=(cx>=clX and cx<clX+clW and cy>=4 and cy<28)
if clHv then setNextFillColor(Lb,0.6,0.15,0.1,0.9) else setNextFillColor(Lb,0.35,0.08,0.05,0.8) end
setNextStrokeColor(Lb,0.8,0.3,0.2,0.7) setNextStrokeWidth(Lb,1)
addBoxRounded(Lb,clX,4,clW,24,3)
setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fT,"X CLOSE",clX+clW/2,16)
if clHv and pr then Out=json.encode({"theme_close"}) end
-- Title
setNextTextAlign(Lx,AlignH_Center,AlignV_Middle) addText(Lx,fB,"COLOR THEME SETTINGS",SW/2,16)
-- Profile name
setNextFillColor(Lt,Txr*0.6,Txg*0.6,Txb*0.6,1) setNextTextAlign(Lt,AlignH_Right,AlignV_Middle)
addText(Lt,fS,"Profile: "..ProfName,SW-8,16)
addLine(Ll,0,32,SW,32)

-- ═══ LAYOUT REGIONS ═══
local elX,elW=0,170           -- element list
local huX,huW=170,40          -- hue bar
local svX,svW=214,256         -- SV grid (16x16)
local svH=256
local vpX=svX+svW+8           -- values panel
local vpW=SW-vpX
local bodyY=36 local bodyH=SH-36-36
]]

  S[4]=[[
-- ═══ ELEMENT LIST ═══
setNextFillColor(Lp,PHr*0.8,PHg*0.8,PHb*0.8,0.5) addBox(Lp,elX,bodyY,elW,bodyH)
setNextTextAlign(Lx,AlignH_Center,AlignV_Middle) addText(Lx,fS,"ELEMENTS",elX+elW/2,bodyY+14)
addLine(Ll,elX,bodyY+28,elX+elW,bodyY+28)
for i=1,8 do
  local ey=bodyY+28+(i-1)*30
  local hv=(cx>=elX and cx<elX+elW and cy>=ey and cy<ey+30)
  local sel=(i==SelElem)
  if sel then
    setNextFillColor(Lp,Ar,Ag,Ab,0.20) setNextStrokeColor(Lp,Ar,Ag,Ab,0.6)
    setNextStrokeWidth(Lp,1) addBox(Lp,elX+2,ey,elW-4,28)
  elseif hv then
    setNextFillColor(Lp,1,1,1,0.06) addBox(Lp,elX+2,ey,elW-4,28)
  end
  -- Color swatch
  local sw=SWATCHES[i]
  setNextFillColor(Lc,sw[1],sw[2],sw[3],1)
  setNextStrokeColor(Lc,Txr*0.5,Txg*0.5,Txb*0.5,0.5) setNextStrokeWidth(Lc,1)
  addBoxRounded(Lc,elX+8,ey+5,18,18,3)
  -- Label
  local L=sel and Lh or Lt
  if sel then setNextFillColor(Lh,Ar,Ag,Ab,1) end
  setNextTextAlign(L,AlignH_Left,AlignV_Middle) addText(L,fT,LABELS[i],elX+32,ey+14)
  if hv and pr then Out=json.encode({"theme_sel_elem",i}) end
end
]]

  S[5]=[[
-- ═══ HUE BAR ═══
local hueY=bodyY+4 local hueH=bodyH-8
local hStep=hueH/36
for i=0,35 do
  local hh=i*10
  local hr,hg,hb=h2r(hh,1,1)
  setNextFillColor(Lc,hr,hg,hb,1) addBox(Lc,huX+4,hueY+i*hStep,huW-8,hStep+1)
  if math.abs(hh-CurH)<5 or (CurH>355 and hh==0) then
    setNextStrokeColor(Ll,1,1,1,1) setNextStrokeWidth(Ll,2)
    addBox(Ll,huX+2,hueY+i*hStep,huW-4,hStep)
  end
end
-- Hue click
if pr and cx>=huX and cx<huX+huW and cy>=hueY and cy<hueY+hueH then
  local h=((cy-hueY)/hueH)*360
  Out=json.encode({"theme_set_hue",h})
end

-- ═══ SV GRID ═══
local svY=bodyY+4
local cellW=svW/16 local cellH=svH/16
for sy=0,15 do
  for sx=0,15 do
    local s=sx/15 local v=1-sy/15
    local gr,gg,gb=h2r(CurH,s,v)
    setNextFillColor(Lc,gr,gg,gb,1) addBox(Lc,svX+sx*cellW,svY+sy*cellH,cellW+0.5,cellH+0.5)
  end
end
-- Crosshair on current S,V
local chx=svX+CurS*15*cellW+cellW/2
local chy=svY+(1-CurV)*15*cellH+cellH/2
setNextStrokeColor(Ll,1,1,1,0.9) setNextStrokeWidth(Ll,1)
addLine(Ll,chx-8,chy,chx+8,chy) addLine(Ll,chx,chy-8,chx,chy+8)
setNextStrokeColor(Ll,0,0,0,0.6) setNextStrokeWidth(Ll,1)
addLine(Ll,chx-7,chy-1,chx+7,chy-1) addLine(Ll,chx-1,chy-7,chx-1,chy+7)
-- SV click
if pr and cx>=svX and cx<svX+svW and cy>=svY and cy<svY+svH then
  local ns=(cx-svX)/svW local nv=1-(cy-svY)/svH
  Out=json.encode({"theme_set_sv",ns,nv})
end
]]

  local vpX = 214 + 256 + 8  -- svX + svW + 8 (must match render-script layout in S[3])

  S[6]=string.format([[
-- ═══ VALUES & PREVIEW ═══
local valY=bodyY+8
-- Preview swatch (split: saved | current)
local pvW=vpW-16 local pvH=60 local pvHalf=math.floor(pvW/2)
local sw0=SAVED_SWATCHES[SelElem]
-- Saved color (left half)
setNextFillColor(Lc,sw0[1],sw0[2],sw0[3],1) addBox(Lc,vpX+8,valY,pvHalf,pvH)
-- Current color (right half)
setNextFillColor(Lc,CurR,CurG,CurB,1) addBox(Lc,vpX+8+pvHalf,valY,pvW-pvHalf,pvH)
-- Rounded border on top layer (transparent fill so colors show through)
setNextFillColor(Lt,0,0,0,0) setNextStrokeColor(Lt,Txr*0.5,Txg*0.5,Txb*0.5,0.6) setNextStrokeWidth(Lt,1)
addBoxRounded(Lt,vpX+8,valY,pvW,pvH,6)
-- Divider line
addLine(Ll,vpX+8+pvHalf,valY+4,vpX+8+pvHalf,valY+pvH-4)
-- Saved side labels
local sv=sw0[1]+sw0[2]+sw0[3]
local scx=vpX+8+pvHalf/2
if sv>1.5 then setNextFillColor(Lt,0,0,0,0.75) else setNextFillColor(Lt,1,1,1,0.75) end
setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fS,"SAVED",scx,valY+18)
if sv>1.5 then setNextFillColor(Lt,0,0,0,0.55) else setNextFillColor(Lt,1,1,1,0.55) end
setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fS,string.format("#%%02X%%02X%%02X",math.floor(sw0[1]*255+0.5),math.floor(sw0[2]*255+0.5),math.floor(sw0[3]*255+0.5)),scx,valY+38)
-- Current side labels
local pv=CurR+CurG+CurB
local ccx=vpX+8+pvHalf+(pvW-pvHalf)/2
if pv>1.5 then setNextFillColor(Lt,0,0,0,0.9) else setNextFillColor(Lt,1,1,1,0.9) end
setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fT,LABELS[SelElem],ccx,valY+18)
if pv>1.5 then setNextFillColor(Lt,0,0,0,0.6) else setNextFillColor(Lt,1,1,1,0.6) end
setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fS,string.format("#%%02X%%02X%%02X",math.floor(CurR*255+0.5),math.floor(CurG*255+0.5),math.floor(CurB*255+0.5)),ccx,valY+38)
valY=valY+70
-- RGB values
setNextFillColor(Lt,Txr*0.6,Txg*0.6,Txb*0.6,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
addText(Lt,fS,"RGB",vpX+8,valY)
setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
addText(Lt,fT,string.format("R: %%d   G: %%d   B: %%d",math.floor(CurR*255+0.5),math.floor(CurG*255+0.5),math.floor(CurB*255+0.5)),vpX+8,valY+14)
valY=valY+38
-- HSV values
setNextFillColor(Lt,Txr*0.6,Txg*0.6,Txb*0.6,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
addText(Lt,fS,"HSV",vpX+8,valY)
setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
addText(Lt,fT,string.format("H: %%d°   S: %%d%%%%   V: %%d%%%%",math.floor(CurH+0.5),math.floor(CurS*100+0.5),math.floor(CurV*100+0.5)),vpX+8,valY+14)
valY=valY+38
-- Hex value
setNextFillColor(Lt,Txr*0.6,Txg*0.6,Txb*0.6,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
addText(Lt,fS,"HEX",vpX+8,valY)
setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
addText(Lt,fT,string.format("#%%02X%%02X%%02X",math.floor(CurR*255+0.5),math.floor(CurG*255+0.5),math.floor(CurB*255+0.5)),vpX+8,valY+14)
valY=valY+42
-- Hint
setNextFillColor(Lt,Txr*0.4,Txg*0.4,Txb*0.4,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
addText(Lt,fS,"Chat: theme ELEMENT #HEX",vpX+8,valY)
setNextFillColor(Lt,Txr*0.4,Txg*0.4,Txb*0.4,1) setNextTextAlign(Lt,AlignH_Left,AlignV_Top)
addText(Lt,fS,"Chat: theme ELEMENT R G B",vpX+8,valY+14)
]], vpX, vpX)

  S[7]=[[
-- ═══ PROFILE BAR (footer) ═══
addLine(Ll,0,SH-36,SW,SH-36)
setNextFillColor(Lp,FTr,FTg,FTb,0.95) addBox(Lp,0,SH-36,SW,36)
local px=8 local py=SH-30 local pH=22 local pG=4
-- Profile name buttons (scrollable)
for i,pn in ipairs(PROFILES) do
  local tw=math.min(100,math.max(50,#pn*8+16))
  if px+tw>SW-280 then break end
  local hv=(cx>=px and cx<px+tw and cy>=py and cy<py+pH)
  local active=(pn==ProfName)
  if active then
    setNextFillColor(Lb,Ar*0.3,Ag*0.3,Ab*0.3,0.9) setNextStrokeColor(Lb,Ar,Ag,Ab,0.9)
  elseif hv then
    setNextFillColor(Lb,BHfr,BHfg,BHfb,0.7) setNextStrokeColor(Lb,BHsr,BHsg,BHsb,0.7)
  else
    setNextFillColor(Lb,BNfr,BNfg,BNfb,0.5) setNextStrokeColor(Lb,BNsr,BNsg,BNsb,0.5)
  end
  setNextStrokeWidth(Lb,1) addBoxRounded(Lb,px,py,tw,pH,3)
  setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fS,pn,px+tw/2,py+pH/2)
  if hv and pr then Out=json.encode({"theme_load",pn}) end
  px=px+tw+pG
end
-- Action buttons
local abX=SW-270
if Btn("+ New",abX,py,55,pH,true) then Out=json.encode({"theme_new"}) end abX=abX+59
if Btn("Save",abX,py,50,pH,true) then Out=json.encode({"theme_save"}) end abX=abX+54
if Btn("Delete",abX,py,55,pH,#PROFILES>1) then Out=json.encode({"theme_delete"}) end abX=abX+59
if Btn("Reset",abX,py,50,pH,true) then Out=json.encode({"theme_reset"}) end
setOutput(Out) requestAnimationFrame(5)
]]
  return table.concat(S)
end

-- ── Init ──────────────────────────────────────────────────────
-- "owner/collection" = an atlas from ScriptRepo (servers with the mod), else a file in autoconf/custom
local ok,res=false,nil
if tostring(CustomAtlas):match("^%w+/[%w_]+$") then ok,res=pcall(require,CustomAtlas:lower()) end
if not (ok and type(res)=="table") then ok,res=pcall(require,"autoconf/custom/"..CustomAtlas) end
if ok and type(res)=="table" then Atlas=res; system.print("[NAV] Loaded custom atlas: "..CustomAtlas)
else
  local ok2,res2=pcall(require,"atlas")
  if ok2 then Atlas=res2; system.print("[NAV] Loaded default atlas")
  else system.print("[NAV] WARNING: No atlas loaded — planet distances unavailable") end
end
LoadData()
LoadAwp()
ThemeSlots=LoadTheme()
Palette=DeriveTheme(ThemeSlots)
CurrentPos=GetCurrentPos()
if screen then screen.activate() end
UpdateChannels()
if navdatabank then system.print("[NAV] Flight-script bank=OK") end
unit.setTimer("nav_tick",1)
unit.setTimer("screen_poll",0.05)
LoadMarkers()
RestoreWaypoint()
-- Title-only panel so players can tell what's running. Lua can't rename the
-- element, so the board's own widget (titled with the PB's in-game name) is
-- hidden instead. pcall: a widget failure must never stop the PB.
if NavWidget then
  pcall(function() unit.hideWidget(); NavPanel=system.createWidgetPanel("Navigator") end)
end
system.print("=== Navigator "..VERSION.." ===  "..ShipID.."  |  type: nhelp")
DrawScreen()


--[[@
slot=-1
event=onStop()
args=
]]
if NavTarget and NavTarget.c then ClearMapWaypoint() end
if MarkOn then system.showScreen(0) end
if NavPanel then pcall(system.destroyWidgetPanel,NavPanel) end
if screen then
  local P=Palette
  screen.setRenderScript(string.format([[
local Lbg=createLayer() local Lt=createLayer() local Lf=createLayer()
local SW,SH=getResolution()
setNextFillColor(Lbg,%f,%f,%f,1) addBox(Lbg,0,0,SW,SH)
local fB=loadFont("Montserrat-Light",28) local fS=loadFont("Montserrat-Light",15)
setDefaultFillColor(Lt,Shape_Text,%f,%f,%f,1)
setDefaultFillColor(Lf,Shape_Text,%f,%f,%f,0.45)
setNextTextAlign(Lt,AlignH_Center,AlignV_Middle) addText(Lt,fB,"◄ NAVIGATOR ►",SW/2,SH/2-18)
setNextTextAlign(Lf,AlignH_Center,AlignV_Middle) addText(Lf,fS,"Offline  —  activate PB to start",SW/2,SH/2+16)
]],P.bgr,P.bgg,P.bgb,  P.ar,P.ag,P.ab,  P.nr,P.ng,P.nb))
end


--[[@
slot=-1
event=onTimer(tag)
args="nav_tick"
]]
CurrentPos=GetCurrentPos()
if AutoFly and NavTarget and not NavTarget.held and NavTarget.t=="route" and CurrentPos then
  local tp=ParsePos(NavTarget.c)
  if tp then
    local dist=CalcDist(CurrentPos,tp)
    local inAtmo=(unit.getAtmosphereDensity() or 0)>0
    local advance
    if inAtmo then
      advance = dist and dist<2000
    else
      local vel=construct.getVelocity()
      local speed=vel and math.sqrt(vel[1]*vel[1]+vel[2]*vel[2]+vel[3]*vel[3]) or 0
      advance = dist and dist<10000 and speed<50
    end
    if advance then
      if NavTarget.stopIdx>=NavTarget.stopTotal then
        AutoFly=false
        if databank then databank.setStringValue("autofly","0") end
        SetStatus("Route complete — Auto Fly off")
      else NextStop() end
    end
  end
end
if StatusMsg~="" and system.getArkTime()>StatusExpiry then StatusMsg="" end
if AwpUntil and system.getArkTime()>AwpUntil then AwpEnd("No answer from the base - in range, on, and running the AWP version?") end
SyncMapWaypoint()
DrawScreen()


--[[@
slot=-1
event=onTimer(tag)
args="mark_tick"
]]
MarkerTick()


--[[@
slot=-1
event=onTimer(tag)
args="awp_tick"
]]
AwpTick()


--[[@
slot=-1
event=onTimer(tag)
args="screen_poll"
]]
if not screen then return end
local raw=screen.getScriptOutput()
-- Empty output = no click this frame: forget the last click so pressing the
-- same button again (ADD STOP, NEXT STOP, MARK WP...) is not swallowed as a repeat.
if not raw or raw=="" then LastScreenOut="" return end
local ok,d=pcall(json.decode,raw)
if not ok or type(d)~="table" then return end
local act=d[1]
-- Same output twice in a row = the same click read again before the screen redrew.
-- (LastScreenOut resets on empty output, so a real second click still counts.)
if raw==LastScreenOut then return end
LastScreenOut=raw
ListTouched=system.getArkTime()
if     act:sub(1,4)=="awp_" then AwpClick(act,d)
elseif act=="scrollwp"  then ScrollWP=math.max(0,ScrollWP+(d[2] or 1))
elseif act=="scrollrt"  then ScrollRT=math.max(0,ScrollRT+(d[2] or 1))
elseif act=="scrollwp_to" then ScrollWP=math.max(0,math.floor(d[2] or 0))
elseif act=="scrollrt_to" then ScrollRT=math.max(0,math.floor(d[2] or 0))
elseif act=="search_clear" then SearchLists("")
elseif act=="search_ask" then PendingAction="search"; SetStatus("Type what to find in Lua chat",30)
elseif act=="sort_near" or act=="sort_name" then SetSort(act=="sort_near")
elseif act=="tab"       then PickStops=false; ListOrders={}; ActiveTab=d[2]; SelWP=""; SelRoute=""; SelStop=0; ScrollWP=0; ScrollRT=0
elseif act=="selwp"     then SelWP=(SelWP==d[2] and "" or d[2]); SelRoute=""; SelStop=0
elseif act=="selrt"     then
  PickStops=false
  if SelRoute==d[2] and SelStop==0 then SelRoute=""; SelWP=""  -- click selected route = deselect
  else SelRoute=d[2]; SelStop=1; SelWP="" end    -- click route = open stops immediately
elseif act=="closestops" then SelStop=0; PickStops=false          -- back button: return to route list, keep selection
elseif act=="selstop"   then SelStop=(SelStop==d[2] and 0 or d[2])
elseif act=="nav_wp"    then SetNavWP(d[2],ActiveTab)
elseif act=="nav_rt"    then SetNavRoute(d[2],ActiveTab,1)
elseif act=="nav_atlas" then
  local pos=AtlasBodyPos(d[2])
  if pos then
    NavTarget={t="wp",n=d[2],c=pos}
    SaveData(); UpdateWaypoint(); SendAutopilot(d[2],pos)
    SetStatus("Navigating: "..d[2])
  end
elseif act=="print_coords" then
  local wname=d[2]
  if wname then
    -- Saved waypoint on this tab first; on the ATLAS tab it's a body name.
    local coords
    local hdg
    for _,wp in ipairs(GetTabWPs()) do
      if wp.n==wname then coords=wp.c; hdg=wp.h break end
    end
    coords=coords or AtlasBodyPos(wname)
    if coords then
      system.print("[WP] "..wname)
      system.print(coords)
      -- A switch-started board's prints never reach the player, so also hand
      -- the coords to the seat's flight script via the shared databank.
      -- Helmsman prints nav_print to the console and clears it.
      if navdatabank then
        navdatabank.setStringValue("nav_print", wname.."|"..coords..HdgSuffix(hdg))
        SetStatus("Coords sent to console: "..wname)
      end
    end
  end
elseif act=="rename" then
  if SelWP~="" then
    PendingAction="rename"; PendingTarget="wp"
    SetStatus("Type new WP name in chat")
  elseif SelRoute~="" and SelStop>0 then
    PendingAction="rename"; PendingTarget=tostring(SelStop)
    SetStatus("Type new stop name in chat")
  elseif SelRoute~="" then
    PendingAction="rename"; PendingTarget="route"
    SetStatus("Type new route name in chat")
  end
elseif act=="setcoords" then
  if SelWP~="" then
    PendingAction="setpos"; PendingTarget="wp"
    SetStatus("Paste ::pos{} coords in chat")
  elseif SelRoute~="" and SelStop>0 then
    PendingAction="setpos"; PendingTarget=tostring(SelStop)
    SetStatus("Paste ::pos{} coords in chat")
  end
elseif act=="newroute" then
  PendingAction="newroute"
  SetStatus("Type new route name in chat")
elseif act=="addstop" then
  if SelRoute~="" then
    PendingAction="addstop"; PickStops=true; SelWP=""
    SetStatus("Click waypoints to add them in order, or type a name / ::pos{} in chat",10)
  end
elseif act=="addstop_done" then
  PickStops=false; if PendingAction=="addstop" then PendingAction="" end
  SetStatus("Done adding stops")
elseif act=="pickstop" then
  if SelRoute~="" and d[2] then AddStop(SelRoute,d[2],ActiveTab) else PickStops=false end
elseif act=="lock_wp" then
  local wname=d[2]
  if wname then
    local wps=GetTabWPs()
    for _,wp in ipairs(wps) do
      if wp.n==wname then wp.lk=true; SaveData(); SetStatus("Locked: "..wname); break end
    end
  end
elseif act=="unlock_wp" then
  local wname=d[2]
  if wname then
    local wps=GetTabWPs()
    for _,wp in ipairs(wps) do
      if wp.n==wname then wp.lk=nil; SaveData(); SetStatus("Unlocked: "..wname); break end
    end
  end
elseif act=="del_sel"  then DelSelected()
elseif act=="next_stop" then NextStop()
elseif act=="prev_stop" then PrevStop()
elseif act=="autofly_on" then
  AutoFly=true
  if databank then databank.setStringValue("autofly","1") end
  SetStatus("Auto Fly: ON")
elseif act=="autofly_off" then
  AutoFly=false
  if databank then databank.setStringValue("autofly","0") end
  SetStatus("Auto Fly: OFF")
elseif act=="clear_nav" then ClearWaypoint();SetStatus("Nav cleared")
elseif act=="mark_wp"   then MarkWP()
elseif act=="mark_stop" then MarkRouteStop()
elseif act=="sync"      then
  if d[2]=="base" then RequestSync(BaseChannel)
  else
    local ch=GetTabOrgChannel()
    if ch then RequestSync(ch) else SetStatus("No channel for this org — do First Sync first") end
  end
elseif act=="push"      then
  if d[2]=="base" then PushToChannel(BaseChannel,PersonalWPs,PersonalRoutes)
  else
    local org=OrgNames[ActiveTab]
    if org and OrgData[org] then PushToChannel(GetTabOrgChannel(),OrgData[org].wps,OrgData[org].routes)
    else SetStatus("No org tab selected") end
  end
elseif act=="settings_open"  then ShowSettings=true
elseif act=="settings_close" then ShowSettings=false; ShowHelp=false
elseif act=="markers_on"  then SetMarkers(true);  SetStatus("Markers: ON")
elseif act=="markers_off" then SetMarkers(false); SetStatus("Markers: OFF")
elseif act=="help_open"  then ShowHelp=true
elseif act=="help_close" then ShowHelp=false  -- back to SETTINGS
elseif act=="firstsync_hint" then SetStatus("Type: firstsync CHANNEL  (channel shown on org sync PB screen)",10)
-- Theme picker actions
elseif act=="open_theme"  then
  ShowThemePicker=true
  local sn=GetActiveProfileName()
  if databank and databank.getStringValue("theme_p_"..sn)==""  then SaveTheme(sn,ThemeSlots) end
elseif act=="theme_close" then ShowThemePicker=false
elseif act=="theme_sel_elem" then PickerElem=d[2] or 1
elseif act=="theme_set_hue" then
  local h=d[2] or 0
  ThemeSlots[PickerElem].h=h; RefreshTheme()
elseif act=="theme_set_sv" then
  local s,v=d[2] or 0.5, d[3] or 0.5
  ThemeSlots[PickerElem].s=math.max(0,math.min(1,s))
  ThemeSlots[PickerElem].v=math.max(0,math.min(1,v))
  RefreshTheme()
elseif act=="theme_save" then
  SaveTheme(GetActiveProfileName(),ThemeSlots)
  SetStatus("Theme saved: "..GetActiveProfileName())
elseif act=="theme_load" then
  local name=d[2] or ""
  local raw=databank and databank.getStringValue("theme_p_"..name) or ""
  if raw~="" then
    local ok2,data=pcall(json.decode,raw)
    if ok2 and data and #data>=8 then
      ThemeSlots=data
      databank.setStringValue("theme_profile_active",name)
      RefreshTheme()
      SetStatus("Loaded: "..name)
    end
  else SetStatus("Profile not found: "..name) end
elseif act=="theme_new" then
  local names=GetThemeProfiles()
  local newName="Theme "..#names+1
  SaveTheme(newName,ThemeSlots)
  SetStatus("Created: "..newName.." (chat: theme rename NAME)")
elseif act=="theme_delete" then
  local name=GetActiveProfileName()
  DeleteTheme(name)
  ThemeSlots=LoadTheme(); RefreshTheme()
  SetStatus("Deleted: "..name)
elseif act=="theme_reset" then
  ThemeSlots=DefaultShipTheme(); RefreshTheme()
  SaveTheme(GetActiveProfileName(),ThemeSlots)
  SetStatus("Theme reset to defaults")
end
DrawScreen()


--[[@
slot=-1
event=onTimer(tag)
args="push_tick"
]]
if not PushSending then unit.setTimer("push_tick",0) return end
if PushQueueIdx>#PushQueue then
  PushSending=false; unit.setTimer("push_tick",0)
  SetStatus("Pushed "..#PushQueue.." items to "..PushQueueCh)
  DrawScreen(); return
end
local item=PushQueue[PushQueueIdx]
if item.type=="wp" then
  emitter.send(PushQueueCh,"<PushWP>"..json.encode(item.data):gsub('"',"@@@"))
elseif item.type=="route" then
  emitter.send(PushQueueCh,"<PushRoute>"..json.encode(item.data):gsub('"',"@@@"))
end
PushQueueIdx=PushQueueIdx+1



--[[@
slot=*
event=onReceived(channel,message)
args=*,*
]]
if channel==AwpChannel() then AwpReceive(message); DrawScreen(); return end
local isOrg=(SyncingChannel~="" and channel==SyncingChannel)

if message:find("<OrgName>",1,true) then
  SyncOrgName=Trim(message:gsub("<OrgName>",""))
  EnsureOrg(SyncOrgName,channel)
end

if message:find("<OrgSyncStart>",1,true) then
  -- Base is sending cached org data; switch routing context
  local body=message:gsub("<OrgSyncStart>","")
  local orgName=body:match("^(.+)|ch:") or body
  local orgCh=body:match("|ch:(.+)$") or ""
  EnsureOrg(orgName,orgCh)
  SyncContext=orgName
end

if message:find("<SyncCount>",1,true) then
  SyncReceived=0; SyncContext="personal"
  if not isOrg then SyncOrgName="" end   -- org syncs send the name just before the count: keep it
  local n=tonumber((message:gsub("<SyncCount>",""))) or 0
  SetStatus("Syncing "..n.." items from "..(isOrg and (SyncOrgName~="" and SyncOrgName or "org") or "base").."...")
end

if message:find("<SyncWP>",1,true) then
  local raw=message:gsub("<SyncWP>",""):gsub("@@@",'"')
  local ok,wp=pcall(json.decode,raw)
  if ok and wp and wp.n and wp.c then
    SyncReceived=(SyncReceived or 0)+1
    if isOrg and SyncOrgName~="" then
      EnsureOrg(SyncOrgName)
      local list=OrgData[SyncOrgName].wps
      local found=false
      for _,e in ipairs(list) do if e.n:lower()==wp.n:lower() then if not e.lk then MergeHdg(e,wp); e.c=wp.c end found=true;break end end
      if not found then table.insert(list,{n=wp.n,c=wp.c,h=tonumber(wp.h)}) end
    elseif SyncContext~="personal" and OrgData[SyncContext] then
      local list=OrgData[SyncContext].wps
      local found=false
      for _,e in ipairs(list) do if e.n:lower()==wp.n:lower() then if not e.lk then MergeHdg(e,wp); e.c=wp.c end found=true;break end end
      if not found then table.insert(list,{n=wp.n,c=wp.c,h=tonumber(wp.h)}) end
    else
      local found=false
      for _,e in ipairs(PersonalWPs) do if e.n:lower()==wp.n:lower() then if not e.lk then MergeHdg(e,wp); e.c=wp.c end found=true;break end end
      if not found then table.insert(PersonalWPs,{n=wp.n,c=wp.c,h=tonumber(wp.h)}) end
    end
  end
end

if message:find("<SyncRoute>",1,true) then
  local raw=message:gsub("<SyncRoute>",""):gsub("@@@",'"')
  local ok,r=pcall(json.decode,raw)
  if ok and r and r.n then
    SyncReceived=(SyncReceived or 0)+1
    local list
    if isOrg and SyncOrgName~="" then
      list=(OrgData[SyncOrgName] and OrgData[SyncOrgName].routes) or PersonalRoutes
    elseif SyncContext~="personal" and OrgData[SyncContext] then
      list=OrgData[SyncContext].routes
    else
      list=PersonalRoutes
    end
    local found=false
    for i,e in ipairs(list) do if e.n:lower()==r.n:lower() then list[i]=r;found=true;break end end
    if not found then table.insert(list,r) end
  end
end
if message:find("<SyncTheme>",1,true) then
  local raw=message:gsub("<SyncTheme>",""):gsub("@@@",'"')
  local ok,th=pcall(json.decode,raw)
  if ok and th and th.n and th.slots and #th.slots==8 then
    SyncReceived=(SyncReceived or 0)+1
    StoreThemeProfileDedup(th.n,th.slots)
  end
end

if message:find("<SyncDenied>",1,true) then
  SetStatus("Sync denied — ask org admin to whitelist you",8)
  DrawScreen(); return
end
if message:find("<PushPending>",1,true) then
  SetStatus("Push queued for admin approval",6)
  DrawScreen(); return
end

if message:find("<SyncComplete>",1,true) then
  table.sort(PersonalWPs,    function(a,b) return a.n:lower()<b.n:lower() end)
  table.sort(PersonalRoutes, function(a,b) return a.n:lower()<b.n:lower() end)
  for _,org in ipairs(OrgNames) do
    if OrgData[org] then
      table.sort(OrgData[org].wps,    function(a,b) return a.n:lower()<b.n:lower() end)
      table.sort(OrgData[org].routes, function(a,b) return a.n:lower()<b.n:lower() end)
    end
  end
  SyncContext="personal"
  if SyncingChannel~="" and channel==SyncingChannel then
    SyncingChannel=""; UpdateChannels()
    system.print("[NAV] Org sync complete — channel closed")
  end
  SaveData()
  SetStatus("Sync done: "..SyncReceived.." items")
end

-- Receive pushed WPs from other ships (base-to-ship) — not typical but supported
if not isOrg and message:find("<PushWP>",1,true) then   -- another member's orgpush isn't a personal place
  local raw=message:gsub("<PushWP>",""):gsub("@@@",'"')
  local ok,wp=pcall(json.decode,raw)
  if ok and wp and wp.n and wp.c then
    local found=false
    for _,e in ipairs(PersonalWPs) do if e.n:lower()==wp.n:lower() then if not e.lk then MergeHdg(e,wp); e.c=wp.c end found=true;break end end
    if not found then table.insert(PersonalWPs,{n=wp.n,c=wp.c,h=tonumber(wp.h)}) end
    SaveData()
  end
end
DrawScreen()


--[[@
slot=-4
event=onInputText(text)
args=*
]]
-- ScriptRepo traffic (servers with the mod: Helmsman or Navigator loading) is not chat
if type(text)=="string" and text:sub(1,2)=="SR" then return end
local t=Trim(text); local lo=t:lower()

-- PendingAction: guided chat from button press
if PendingAction~="" then
  local pa=PendingAction; local pt=PendingTarget
  PendingAction=""; PendingTarget=""
  if pa=="rename" then
    if pt=="wp" then TabRenameWP(SelWP,t,ActiveTab)
    elseif pt=="route" then TabRenameRoute(SelRoute,t,ActiveTab)
    else
      local si=tonumber(pt)
      if si then
        local routes=(ActiveTab==0) and PersonalRoutes or (OrgData[OrgNames[ActiveTab]] and OrgData[OrgNames[ActiveTab]].routes) or {}
        for _,r in ipairs(routes) do
          if r.n==SelRoute and r.pts[si] then r.pts[si].label=t; SaveData(); SetStatus("Stop "..si.." renamed") end
        end
      end
    end
  elseif pa=="setpos" then
    if not ParsePos(t) then SetStatus("Bad coords — use ::pos{0,0,x,y,z}")
    elseif pt=="wp" then TabAddWP(SelWP,t,ActiveTab)
    else
      local si=tonumber(pt)
      if si then
        local routes=(ActiveTab==0) and PersonalRoutes or (OrgData[OrgNames[ActiveTab]] and OrgData[OrgNames[ActiveTab]].routes) or {}
        for _,r in ipairs(routes) do
          if r.n==SelRoute and r.pts[si] then r.pts[si].c=t; SaveData(); SetStatus("Stop "..si.." updated") end
        end
      end
    end
  elseif pa=="awp_rename" then AwpRename(pt,t)
  elseif pa=="search" then SearchLists(Trim(t:gsub("^[Ss][Ee][Aa][Rr][Cc][Hh]%s+","")))
  elseif pa=="newroute" then TabAddRoute(t,ActiveTab)
  elseif pa=="addstop" then
    if SelRoute~="" then AddStops(SelRoute,t,ActiveTab) end
  end
  DrawScreen(); return
end

if lo=="nhelp" or lo=="navhelp" then
  system.print("═══════════════════════════════════════")
  system.print("  NAVIGATOR v2.4.0  CHAT COMMANDS  (nhelp)")
  system.print("═══════════════════════════════════════")
  system.print("── Waypoints ─────────────────────────")
  system.print("add NAME           save current pos as WP")
  system.print("add NAME ::pos{..} save coords as WP")
  system.print("  (using an existing WP name moves that WP to the new spot)")
  system.print("heading            which way the ship faces now (0 = north, 90 = east)")
  system.print("heading 45         selected WP's parking heading for Helmsman")
  system.print("  (also: heading here, heading clear, heading NAME > 45)")
  system.print("lock / unlock      lock selected WP (won't push or be overwritten by sync)")
  system.print("  (also: lock NAME, unlock NAME, or click LK at the right end of a WP row)")
  system.print("del                delete the selected WP, stop or route")
  system.print("  (type it twice to confirm, or use DEL then CONFIRM on screen)")
  system.print("rename NEWNAME     rename selected WP or route")
  system.print("setpos ::pos{..}   update selected WP coords")
  system.print("nav                navigate to selected WP")
  system.print("── Routes (select the route first) ───")
  system.print("newroute NAME      create empty route")
  system.print("addstop WAYPOINT NAME   add a saved waypoint as the last stop")
  system.print("addstop ::pos{..}       add coordinates as the last stop")
  system.print("addstop NAME; NAME; ... add several stops, in that order")
  system.print("delstop N          remove stop N from selected route")
  system.print("del                delete selected route")
  system.print("nav                start route from stop 1")
  system.print("next / prev        next / previous stop")
  system.print("── Build a route ─────────────────────")
  system.print("1. newroute Ore Run")
  system.print("2. click Ore Run in ROUTES to select it")
  system.print("3. addstop Home; Mine; ::pos{0,2,1.5,20.1,90}")
  system.print("   (or click ADD STOP, then click waypoints in order)")
  system.print("Stops fly in the order added.")
  system.print("── Sync / Push ───────────────────────")
  system.print("sync               sync personal from base")
  system.print("orgsync            sync org from org base (current tab)")
  system.print("firstsync CHANNEL  first-time org sync, e.g: firstsync NavOrg")
  system.print("push               push personal to base")
  system.print("orgpush            push org data to org base (current tab)")
  system.print("── AWP mode (SETTINGS > AWP MODE) ────")
  system.print("add NAME [::pos{..}] saves an AWP point while AWP mode is on")
  system.print("awpunlock NAME     free a point locked by another ship")
  system.print("── Import ────────────────────────────")
  system.print("importarch         import Arch SavedLocations as WPs from navdatabank")
  system.print("importsaga         import all SAGA routes from navdatabank")
  system.print("── Atlas ─────────────────────────────")
  system.print("search NAME        find it in your places, routes, orgs and the atlas")
  system.print("search             show everything again")
  system.print("sort near / name   lists nearest first, or by name")
  system.print("── List ──────────────────────────────")
  system.print("list               list all personal WPs")
  system.print("routes             list all personal routes")
  system.print("status             show current nav target")
  system.print("── World markers ─────────────────────")
  system.print("markers on/off     dots over saved WPs and route starts")
  system.print("markers count N    how many (nearest first)")
  system.print("markers rate N     updates per second (5-60)")
  system.print("── Theme ─────────────────────────────")
  system.print("theme              show all theme colors")
  system.print("theme accent #HEX  set element by hex")
  system.print("theme accent R G B set element by RGB 0-255")
  system.print("theme save [NAME]  save current theme")
  system.print("theme load NAME    load a saved theme")
  system.print("theme profiles     list saved profiles")
  system.print("theme export       export as copyable string")
  system.print("theme import T:..  import from string")
  system.print("theme push         send theme to base (no copy/paste — pulled on next sync)")
  system.print("theme reset        restore defaults")
  return
end

-- heading / heading N|here|clear (selected WP) / heading NAME > N|here|clear
if lo=="heading" then ReportHeading(); DrawScreen(); return end
if lo:match("^heading%s") then
  local hdN,hdA=t:match("^%S+%s+(.-)>(.*)$")
  if not hdN then hdN=SelWP; hdA=t:match("^%S+%s+(.*)$") end
  hdN=Trim(hdN or ""); hdA=Trim(hdA or "")
  if hdN=="" or hdA=="" then SetStatus("Select a WP, then: heading N (0-360), here, or clear")
  else SetWPHeading(GetTabWPs(),hdN,hdA) end
  DrawScreen(); return
end

-- add NAME [coords]
local addN,addC=t:match("^[Aa][Dd][Dd]%s+(.-)%s*(::pos%b{})")
if not addN then addN=t:match("^[Aa][Dd][Dd]%s+(.+)") end  -- no coords = use current pos
if addN then
  addN=Trim(addN)
  if AwpMode then
    if addC and not ParsePos(addC) then SetStatus("Bad coords. Use ::pos{0,0,x,y,z}") else AwpAdd(addN,addC) end
    DrawScreen(); return
  end
  if addC and addC~="" then
    if ParsePos(addC) then TabAddWP(addN,addC,ActiveTab)
    else SetStatus("Bad coords. Use ::pos{0,0,x,y,z}") end
  else
    local p=GetCurrentPosStr()
    if p then TabAddWP(addN,p,ActiveTab,true,HdgCapture()) else SetStatus("No position — core connected?") end
  end
  DrawScreen(); return
end

-- awpunlock NAME: frees a point locked by a ship that's gone or was redeployed
local auN=t:match("^[Aa][Ww][Pp][Uu][Nn][Ll][Oo][Cc][Kk]%s+(.+)")
if auN then
  local w=AwpFind(auN)
  if AwpBusy() then DrawScreen(); return end
  if w then w.by=nil; w.d=true; w.f=true; SaveAwp() end
  SetStatus(w and "Unlocked: "..w.n or "Point not found: "..auN); DrawScreen(); return
end

-- newroute NAME
local nrN=t:match("^[Nn][Ee][Ww][Rr][Oo][Uu][Tt][Ee]%s+(.+)")
if nrN then TabAddRoute(Trim(nrN),ActiveTab); DrawScreen(); return end

-- addstop ARG (requires a route selected)
local asA=t:match("^[Aa][Dd][Dd][Ss][Tt][Oo][Pp]%s+(.*)")
if asA then
  asA=Trim(asA)
  if SelRoute=="" then SetStatus("Select a route first") else AddStops(SelRoute,asA,ActiveTab) end
  DrawScreen(); return
end

-- delstop N
local dsN=t:match("^[Dd][Ee][Ll][Ss][Tt][Oo][Pp]%s+(%d+)")
if dsN then
  local i=tonumber(dsN)
  if SelRoute=="" then SetStatus("Select a route first")
  else
    -- same arm-then-confirm as del (shares DelArmKey, so CONFIRM on screen also works)
    local key="stop:"..SelRoute..":"..i
    if DelArmKey==key and system.getArkTime()<DelArmUntil then
      DelArmKey=""; DelArmUntil=0; DelStop(SelRoute,i,ActiveTab)
    else
      DelArmKey=key; DelArmUntil=system.getArkTime()+15
      SetStatus("Type delstop "..i.." again to delete stop "..i.." of "..SelRoute,15)
    end
  end
  DrawScreen(); return
end

-- rename NEWNAME
local rnN=t:match("^[Rr][Ee][Nn][Aa][Mm][Ee]%s+(.+)")
if rnN then
  rnN=Trim(rnN)
  if SelWP~="" then TabRenameWP(SelWP,rnN,ActiveTab)
  elseif SelRoute~="" then TabRenameRoute(SelRoute,rnN,ActiveTab)
  else SetStatus("Select a WP or route first") end
  DrawScreen(); return
end

-- setpos ::pos{...}
local spC=t:match("^[Ss][Ee][Tt][Pp][Oo][Ss]%s+(.*)")
if spC then
  spC=Trim(spC)
  if not ParsePos(spC) then SetStatus("Bad coords. Use ::pos{0,0,x,y,z}") DrawScreen(); return end
  if SelWP~="" then
    TabAddWP(SelWP,spC,ActiveTab)  -- AddWP detects existing name → updates
  elseif SelRoute~="" and SelStop>0 then
    local routes=(ActiveTab==0) and PersonalRoutes or (OrgData[OrgNames[ActiveTab]] and OrgData[OrgNames[ActiveTab]].routes) or {}
    for _,r in ipairs(routes) do
      if r.n==SelRoute and r.pts[SelStop] then
        r.pts[SelStop].c=spC; SaveData(); SetStatus("Stop "..SelStop.." updated")
      end
    end
  else SetStatus("Select a WP or a stop first") end
  DrawScreen(); return
end

-- search NAME  (every tab)
local srQ=t:match("^[Ss][Ee][Aa][Rr][Cc][Hh]%s*(.*)")
if srQ~=nil then SearchLists(Trim(srQ)); DrawScreen(); return end

if lo=="sort" or lo:match("^sort%s") then
  local how=Trim(lo:sub(5))
  if how=="near" or how=="nearest" or how=="distance" then SetSort(true)
  elseif how=="name" or how=="az" then SetSort(false)
  else SetStatus("Lists: "..(SortNear and "nearest first" or "by name").."  (sort near / sort name)",8) end
  DrawScreen(); return
end

-- lock / unlock WPNAME
local lkN=(t.." "):match("^[Ll][Oo][Cc][Kk]%s+(.*)")
if lkN~=nil then
  lkN=Trim(lkN); if lkN=="" then lkN=SelWP end
  if lkN=="" then SetStatus("Select a WP or: lock WPNAME") DrawScreen(); return end
  local wps=GetTabWPs()
  for _,wp in ipairs(wps) do if wp.n:lower()==lkN:lower() then wp.lk=true; SaveData(); SetStatus("Locked: "..wp.n) DrawScreen(); return end end
  SetStatus("WP not found: "..lkN); DrawScreen(); return
end
local ulN=(t.." "):match("^[Uu][Nn][Ll][Oo][Cc][Kk]%s+(.*)")
if ulN~=nil then
  ulN=Trim(ulN); if ulN=="" then ulN=SelWP end
  if ulN=="" then SetStatus("Select a WP or: unlock WPNAME") DrawScreen(); return end
  local wps=GetTabWPs()
  for _,wp in ipairs(wps) do if wp.n:lower()==ulN:lower() then wp.lk=nil; SaveData(); SetStatus("Unlocked: "..wp.n) DrawScreen(); return end end
  SetStatus("WP not found: "..ulN); DrawScreen(); return
end

-- del
if lo=="del" then DelSelected(true); DrawScreen(); return end

-- nav (navigate to selected item)
if lo=="nav" then
  if SelWP~="" then SetNavWP(SelWP,ActiveTab)
  elseif SelRoute~="" then SetNavRoute(SelRoute,ActiveTab,1)
  else SetStatus("Select a WP or route first") end
  DrawScreen(); return
end

if lo=="nav off" or lo=="nav clear" then
  ClearWaypoint(); SetStatus("Nav cleared"); DrawScreen(); return
end

if lo:match("^%S+")=="markers" then MarkerCommand(Trim(lo:sub(8))); return end
if lo=="next" then NextStop(); DrawScreen(); return end
if lo=="prev" then PrevStop(); DrawScreen(); return end

local fsCh=t:match("^[Ff][Ii][Rr][Ss][Tt][Ss][Yy][Nn][Cc]%s+(.+)")
if fsCh then
  fsCh=Trim(fsCh)
  -- match against known org channels case-insensitively so "navorg" finds "NavOrg"
  local resolved=fsCh
  for _,org in ipairs(OrgNames) do
    local ch=(OrgData[org] and OrgData[org].channel) or ""
    if ch:lower()==fsCh:lower() then resolved=ch; break end
  end
  RequestSync(resolved); DrawScreen(); return
end
if lo=="firstsync" then SetStatus("Usage: firstsync CHANNEL  (channel shown on org sync PB screen)",8); DrawScreen(); return end
if lo=="sync"    then RequestSync(BaseChannel);                                DrawScreen(); return end
if lo=="orgsync" then
  local ch=GetTabOrgChannel()
  if ch then RequestSync(ch) else SetStatus("No org tab — use org menu to sync") end
  DrawScreen(); return
end
if lo=="push"    then PushToChannel(BaseChannel,PersonalWPs,PersonalRoutes);  DrawScreen(); return end
if lo=="orgpush" then
  local org=OrgNames[ActiveTab]
  if org and OrgData[org] then PushToChannel(GetTabOrgChannel(),OrgData[org].wps,OrgData[org].routes)
  else SetStatus("Switch to an org tab first") end
  DrawScreen(); return
end

if lo=="status" then
  if not NavTarget then system.print("[NAV] No target") return end
  local tp=ParsePos(NavTarget.c); local cp=GetCurrentPos(); local dist="---"
  if tp and cp then dist=FormatDist(CalcDist(cp,tp)) end
  system.print("[NAV] "..(NavTarget.t=="route" and "[ROUTE] " or "[WP] ")..NavTarget.n.."  |  "..dist)
  if NavTarget.t=="route" then system.print("[NAV] Stop "..NavTarget.stopIdx.."/"..NavTarget.stopTotal) end
  return
end

if lo=="navdbkeys" then
  if not navdatabank then system.print("[NAV] navdatabank not linked") return end
  local raw=navdatabank.getKeyList()
  local list=type(raw)=="table" and raw or {}
  system.print("[NAV] navdatabank keys ("..#list.."):")
  for _,k in ipairs(list) do system.print("  "..tostring(k)) end
  return
end

if lo=="list" then
  system.print("─── PERSONAL WPs ("..#PersonalWPs..") ───")
  for i,wp in ipairs(PersonalWPs) do system.print(i..".  "..wp.n.."  "..wp.c) end
  return
end

if lo=="routes" then
  system.print("─── PERSONAL ROUTES ("..#PersonalRoutes..") ───")
  for i,r in ipairs(PersonalRoutes) do
    system.print(i..".  "..r.n.."  ("..#r.pts.." stops)")
    for j,s in ipairs(r.pts) do system.print("    "..j..".  "..(s.label or s.c)) end
  end
  return
end

-- importarch
if lo=="importarch" then
  if not navdatabank then SetStatus("navdatabank not linked — share the Arch databank with the Navigator",8); DrawScreen(); return end
  local raw=navdatabank.getStringValue("SavedLocations")
  if not raw or raw=="" then SetStatus("No SavedLocations key found in navdatabank",8); DrawScreen(); return end
  local ok,locs=pcall(json.decode,raw)
  if not ok or type(locs)~="table" then SetStatus("Failed to parse SavedLocations",8); DrawScreen(); return end
  local imported=0
  for _,loc in ipairs(locs) do
    local name=loc.name or loc.n
    local p=loc.position
    if name and name~="" and p and p.x and p.y and p.z then
      local posStr=string.format("::pos{0,0,%.4f,%.4f,%.4f}",p.x,p.y,p.z)
      local found=false
      for i,wp in ipairs(PersonalWPs) do
        if wp.n:lower()==name:lower() then PersonalWPs[i].c=posStr; found=true; break end
      end
      if not found then table.insert(PersonalWPs,{n=name,c=posStr}) end
      imported=imported+1
    end
  end
  if imported>0 then
    table.sort(PersonalWPs,function(a,b) return a.n:lower()<b.n:lower() end)
    SaveData(); SetStatus("Imported "..imported.." WPs from Arch")
  else SetStatus("No locations found in SavedLocations") end
  DrawScreen(); return
end

-- importsaga
if lo=="importsaga" then
  if not navdatabank then SetStatus("navdatabank not linked — share the SAGA databank with the Navigator",8); DrawScreen(); return end
  local raw=navdatabank.getStringValue("SagaRoutes")
  if not raw or raw=="" then SetStatus("No SagaRoutes key found in navdatabank",8); DrawScreen(); return end
  local fn=load("return "..raw)
  if not fn then SetStatus("Could not parse SagaRoutes data",8); DrawScreen(); return end
  local ok,sagaRoutes=pcall(fn)
  if not ok or type(sagaRoutes)~="table" then SetStatus("Failed to read SagaRoutes",8); DrawScreen(); return end
  local imported=0
  for _,r in ipairs(sagaRoutes) do
    local name=r.n or r.ln or ("Import "..imported+1)
    if r.p and #r.p>0 then
      local pts={}
      for _,stop in ipairs(r.p) do
        if stop.c and stop.c.x and stop.c.y and stop.c.z then
          local posStr=string.format("::pos{0,0,%.4f,%.4f,%.4f}",stop.c.x,stop.c.y,stop.c.z)
          table.insert(pts,{c=posStr,label=(stop.n~="" and stop.n or nil)})
        end
      end
      if #pts==1 then
        -- single stop → import as WP
        local found=false
        for i,wp in ipairs(PersonalWPs) do
          if wp.n:lower()==name:lower() then PersonalWPs[i].c=pts[1].c; found=true; break end
        end
        if not found then table.insert(PersonalWPs,{n=name,c=pts[1].c}) end
        imported=imported+1
      elseif #pts>1 then
        -- multi-stop → import as route
        local found=false
        for i,er in ipairs(PersonalRoutes) do
          if er.n:lower()==name:lower() then PersonalRoutes[i]={n=name,pts=pts}; found=true; break end
        end
        if not found then table.insert(PersonalRoutes,{n=name,pts=pts}) end
        imported=imported+1
      end
    end
  end
  if imported>0 then
    table.sort(PersonalRoutes,function(a,b) return a.n:lower()<b.n:lower() end)
    SaveData(); SetStatus("Imported "..imported.." routes from SAGA")
  else SetStatus("No routes found in SagaRoutes") end
  DrawScreen(); return
end

-- ── Theme commands ────────────────────────────────────────────
if lo:sub(1,5)=="theme" then
  local arg=Trim(t:sub(6))
  local argLo=arg:lower()

  if arg=="" or argLo=="show" or argLo=="list" then
    system.print("══��� THEME COLORS ════════════════════")
    for i=1,8 do
      local s=ThemeSlots[i]
      local r,g,b=HSV2RGB(s.h,s.s,s.v)
      system.print(string.format("  %-12s H:%3d S:%3d%% V:%3d%%  %s",
        THEME_SLOT_LABELS[i],math.floor(s.h+0.5),math.floor(s.s*100+0.5),
        math.floor(s.v*100+0.5),RGB2Hex(r,g,b)))
    end
    system.print("  Profile: "..GetActiveProfileName())
    system.print("  theme ELEMENT #HEX | R G B")
    system.print("  theme save/load/delete/profiles/export/import/push/reset/rename")
    DrawScreen(); return
  end

  -- theme save NAME
  local saveName=arg:match("^[Ss][Aa][Vv][Ee]%s+(.+)")
  if saveName then
    SaveTheme(Trim(saveName),ThemeSlots); RefreshTheme()
    SetStatus("Theme saved: "..Trim(saveName)); DrawScreen(); return
  end
  if argLo=="save" then
    SaveTheme(GetActiveProfileName(),ThemeSlots)
    SetStatus("Saved: "..GetActiveProfileName()); DrawScreen(); return
  end

  -- theme load NAME
  local loadName=arg:match("^[Ll][Oo][Aa][Dd]%s+(.+)")
  if loadName then
    loadName=Trim(loadName)
    local raw=databank and databank.getStringValue("theme_p_"..loadName) or ""
    if raw~="" then
      local ok3,data=pcall(json.decode,raw)
      if ok3 and data and #data>=8 then
        ThemeSlots=data; databank.setStringValue("theme_profile_active",loadName)
        RefreshTheme(); SetStatus("Loaded: "..loadName)
      else SetStatus("Invalid profile data") end
    else SetStatus("Profile not found: "..loadName) end
    DrawScreen(); return
  end

  -- theme delete NAME
  local delName=arg:match("^[Dd][Ee][Ll][Ee][Tt][Ee]%s+(.+)")
  if delName then
    DeleteTheme(Trim(delName)); ThemeSlots=LoadTheme(); RefreshTheme()
    SetStatus("Deleted: "..Trim(delName)); DrawScreen(); return
  end

  -- theme rename NAME
  local renName=arg:match("^[Rr][Ee][Nn][Aa][Mm][Ee]%s+(.+)")
  if renName then
    local oldName=GetActiveProfileName()
    local newName=Trim(renName)
    SaveTheme(newName,ThemeSlots)
    if oldName~=newName then DeleteTheme(oldName) end
    SetStatus("Renamed to: "..newName); DrawScreen(); return
  end

  -- theme profiles
  if argLo=="profiles" then
    local names=GetThemeProfiles()
    system.print("═══ THEME PROFILES ══════════════════")
    for i,n in ipairs(names) do
      local mark=(n==GetActiveProfileName()) and " ◄" or ""
      system.print("  "..i..". "..n..mark)
    end
    return
  end

  -- theme export NAME
  local expName=arg:match("^[Ee][Xx][Pp][Oo][Rr][Tt]%s*(.*)")
  if expName~=nil then
    local name=(expName~="" and Trim(expName)) or GetActiveProfileName()
    local str=ExportTheme(name,ThemeSlots)
    system.print(str)
    SetStatus("Exported — copy the line above"); DrawScreen(); return
  end

  -- theme import THEME:...
  local importArg=arg:match("^[Ii][Mm][Pp][Oo][Rr][Tt]%s+(.+)") or arg
  if importArg:sub(1,6)=="THEME:" then
    local iName,iSlots=ImportTheme(importArg)
    if iName and iSlots then
      ThemeSlots=iSlots; SaveTheme(iName,iSlots); RefreshTheme()
      SetStatus("Imported: "..iName)
    else SetStatus("Invalid import string") end
    DrawScreen(); return
  end

  -- theme push (send active theme to base, no chat copy/paste needed)
  if argLo=="push" then
    if not emitter then SetStatus("No emitter") else
      emitter.send(BaseChannel,"<PushTheme>"..json.encode({n=GetActiveProfileName(),slots=ThemeSlots}):gsub('"',"@@@"))
      SetStatus("Theme pushed to base: "..GetActiveProfileName())
    end
    DrawScreen(); return
  end

  -- theme reset
  if argLo=="reset" then
    ThemeSlots=DefaultShipTheme(); RefreshTheme()
    SaveTheme(GetActiveProfileName(),ThemeSlots)
    SetStatus("Theme reset to defaults"); DrawScreen(); return
  end

  -- theme ELEMENT #HEX  or  theme ELEMENT R G B
  for i,name in ipairs(THEME_SLOT_NAMES) do
    if argLo:sub(1,#name)==name:lower() then
      local rest=Trim(arg:sub(#name+1))
      local hex=rest:match("^(#%x%x%x%x%x%x)$")
      if hex then
        local r,g,b=Hex2RGB(hex)
        if r then
          local h,s,v=RGB2HSV(r,g,b)
          ThemeSlots[i]={h=h,s=s,v=v}; RefreshTheme()
          SaveTheme(GetActiveProfileName(),ThemeSlots)
          SetStatus(THEME_SLOT_LABELS[i].." set to "..hex)
        else SetStatus("Invalid hex code") end
        DrawScreen(); return
      end
      local rv,gv,bv=rest:match("^(%d+)%s+(%d+)%s+(%d+)$")
      if rv then
        local r,g,b=tonumber(rv)/255,tonumber(gv)/255,tonumber(bv)/255
        r,g,b=math.min(1,math.max(0,r)),math.min(1,math.max(0,g)),math.min(1,math.max(0,b))
        local h,s,v=RGB2HSV(r,g,b)
        ThemeSlots[i]={h=h,s=s,v=v}; RefreshTheme()
        SaveTheme(GetActiveProfileName(),ThemeSlots)
        SetStatus(THEME_SLOT_LABELS[i].." set to "..RGB2Hex(r,g,b))
        DrawScreen(); return
      end
    end
  end

  SetStatus("Unknown theme command. Type: theme"); DrawScreen(); return
end

if HELM_WORDS[lo:match("^(%S+)") or ""] then return end  -- Helmsman's command
SetStatus("Unknown: '"..lo.."'  type nhelp")
DrawScreen()
