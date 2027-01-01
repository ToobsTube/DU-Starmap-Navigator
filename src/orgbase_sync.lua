-- ================================================================
-- NAVIGATOR ORG BASE - SYNC PB v2.4.0
-- Dual Universe Navigation System
--
-- PURPOSE: Read-only sync server. Safe to give "use element" to all
-- org members — it never changes the org's saved places. Pushed places are
-- only queued on the databank; the Admin PB is what adds them.
-- The screen shows the channel name and org name so any member can
-- configure their ship without asking for help.
--
-- SLOT CONNECTIONS: link to ANY slot, in any order — auto-detected at startup.
--   Required: Screen Unit, Databank (SHARED databank — same one orgbase_admin uses),
--   Receiver, Emitter
-- Check the Lua console after activating for a "[ORG-SYNC] slot1=..." line
-- confirming what was detected as what.
--
-- Channel and org name are read from databank (set by Admin PB).
-- No --export fields — nothing for members to tamper with.
-- ================================================================

--[[@
slot=-5
event=onStart()
args=
]]
function Trim(s) return (s or ""):match("^%s*(.-)%s*$") end

-- ── Theme utilities (read-only) ─────────────────────────────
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

function DefaultOrgTheme()
  return {
    {h=30, s=0.85,v=0.65},  -- accent (warm amber)
    {h=20, s=0.50,v=0.02},  -- background (dark brown)
    {h=0,  s=0,   v=0.82},  -- text
    {h=40, s=1.0, v=1.0},   -- header (orange-gold)
    {h=30, s=1.0, v=0.22},  -- btnNormal (dark brown buttons)
    {h=30, s=0.85,v=0.55},  -- btnHover (brighter brown hover)
    {h=30, s=0.85,v=0.55},  -- selected (warm selection)
    {h=140,s=0.70,v=1.0},   -- route (green)
  }
end

function DeriveTheme(slots)
  local p={}
  p.ar,p.ag,p.ab=HSV2RGB(slots[1].h,slots[1].s,slots[1].v)
  local mx=math.max(p.ar,p.ag,p.ab,0.001)
  p.nr,p.ng,p.nb=p.ar/mx,p.ag/mx,p.ab/mx
  p.bgr,p.bgg,p.bgb=HSV2RGB(slots[2].h,slots[2].s,slots[2].v)
  p.txr,p.txg,p.txb=HSV2RGB(slots[3].h,slots[3].s,slots[3].v)
  p.hdr,p.hdg,p.hdb=HSV2RGB(slots[4].h,slots[4].s,slots[4].v)
  p.str,p.stg,p.stb=1.0,0.78,0.2
  p.lnr,p.lng,p.lnb=HSV2RGB(slots[1].h,slots[1].s*0.5,slots[1].v*0.4)
  p.bnfr,p.bnfg,p.bnfb=HSV2RGB(slots[5].h,slots[5].s,slots[5].v)
  p.bnsr,p.bnsg,p.bnsb=HSV2RGB(slots[5].h,slots[5].s*0.85,math.min(slots[5].v*1.6,1))
  p.bhfr,p.bhfg,p.bhfb=HSV2RGB(slots[6].h,slots[6].s,slots[6].v)
  p.bhsr,p.bhsg,p.bhsb=HSV2RGB(slots[6].h,slots[6].s*0.75,math.min(slots[6].v*1.35,1))
  p.slr,p.slg,p.slb=HSV2RGB(slots[7].h,slots[7].s,slots[7].v)
  p.rtr,p.rtg,p.rtb=HSV2RGB(slots[8].h,slots[8].s,slots[8].v)
  p.phdr,p.phdg,p.phdb=HSV2RGB(slots[1].h,slots[1].s*0.6,slots[1].v*0.12)
  p.ftr,p.ftg,p.ftb=HSV2RGB(slots[2].h,slots[2].s*0.7,math.max(slots[2].v*1.5,0.06))
  p.dmr,p.dmg,p.dmb=p.txr*0.51,p.txg*0.51,p.txb*0.76
  return p
end

function LoadTheme()
  if not databank then return DefaultOrgTheme() end
  local name=databank.getStringValue("orgtheme_profile_active")
  if name=="" then return DefaultOrgTheme() end
  local raw=databank.getStringValue("orgtheme_p_"..name)
  if raw=="" then return DefaultOrgTheme() end
  local ok,data=pcall(json.decode,raw)
  if not ok or not data then return DefaultOrgTheme() end
  if #data<8 then return DefaultOrgTheme() end
  for i=1,8 do
    if type(data[i])~="table" or not data[i].h then return DefaultOrgTheme() end
  end
  return data
end


--[[@
slot=-1
event=onStart()
args=
]]

-- ── Slot auto-detect ────────────────────────────────────────────
-- Link Screen, Databank, Receiver, Emitter to ANY of the PB's slots, in any
-- order — same technique as the other Navigator PBs (see src/ship_noscreen.lua
-- for the full write-up). Check the Lua console on startup ("[ORG-SYNC]
-- slot1=...") to confirm what got detected.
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
  -- the right method on some element type, it just silently returns nil.
  local function tryName(s)
    local ok,n=pcall(function() return s.getName() end)
    if ok and n and n~="" then return n end
    return nil
  end
  -- Literal slotN references only — DU's sandbox does not support building
  -- these names dynamically (e.g. _ENV["slot"..i]) and silently fails.
  local raw={slot1,slot2,slot3,slot4,slot5,slot6,slot7,slot8,slot9,slot10}
  for i,s in ipairs(raw) do
    local kind=probe(s)
    if kind=="databank" and not databank then databank=s
    elseif kind=="receiver" and not receiver then receiver=s
    elseif kind=="emitter"  and not emitter  then emitter=s
    elseif kind=="screen"   and not screen   then screen=s
    end
  end
  local dbg={}
  for i,s in ipairs(raw) do
    local role=(s==databank and "databank") or (s==receiver and "receiver")
      or (s==emitter and "emitter") or (s==screen and "screen") or "unrecognized"
    local nm=tryName(s)
    local cls=(role=="unrecognized") and classOf(s) or nil
    table.insert(dbg,"slot"..i.."="..role..(nm and ("("..nm..")") or "")..(cls and ("[class:"..cls.."]") or ""))
  end
  system.print("[ORG-SYNC] "..(#dbg>0 and table.concat(dbg,"  ") or "no slots linked"))
end

local VERSION   = "v2.4.0"
OrgChannel      = "NavOrg"   -- fallback; overridden by databank
OrgName         = "Org"      -- fallback; overridden by databank
WaypointList    = {}
RouteList       = {}
Whitelist       = {}  -- {[playerID]=displayName}
SendQueue       = {}
SendIndex       = 1
Sending         = false
RequestCount    = 0
LastRequester   = "---"
DeniedCount     = 0
PendingSession  = nil  -- {pid,shipID,count,received,queued,ok,t} — active push; ok = whitelisted, no approval needed

-- Theme state (read-only from shared databank)
ThemeSlots      = nil
Palette         = nil

function LoadData()
  if not databank then WaypointList={};RouteList={};return end
  local function jd(k) local v=databank.getStringValue(k); return (v and v~="") and json.decode(v) or nil end
  WaypointList = jd("waypoints") or {}
  RouteList    = jd("routes")    or {}
  Whitelist    = jd("org_whitelist") or {}
  local ch=databank.getStringValue("org_channel")
  if ch and ch~="" then OrgChannel=ch end
  local nm=databank.getStringValue("org_name")
  if nm and nm~="" then OrgName=nm end
end

function IsWhitelisted(pid)
  return Whitelist[pid]~=nil
end

-- Remember who has been here, so the Admin PB's addmember works with just a name.
function NotePlayer(msg)
  local pid,pname=ParsePID(msg),ParsePlayerName(msg)
  if not databank or pid=="0" or pname=="Unknown" then return end
  local v=databank.getStringValue("org_seen")
  local seen=(v and v~="") and json.decode(v) or {}
  if seen[pid]==pname then return end
  seen[pid]=pname
  databank.setStringValue("org_seen",json.encode(seen))
end

function ParsePID(msg)
  return msg:match("|pid:(%d+)") or "0"
end

function ParsePlayerName(msg)
  return msg:match("|pname:([^|]+)") or "Unknown"
end

function ParseShipID(msg)
  return msg:match("^(.+)|pid:") or msg
end

function LoadPending()
  if not databank then return {},{}  end
  local function jd(k) local v=databank.getStringValue(k); return (v and v~="") and json.decode(v) or nil end
  return jd("pending_wps") or {}, jd("pending_routes") or {}
end

-- Would adding this pushed place or route change nothing? (same name, spot and
-- parking heading, or same stops). Same check as in orgbase_admin.lua.
function Unchanged(kind,d)
  local function eq(a,b) return tostring(a or ""):gsub("%s","")==tostring(b or ""):gsub("%s","") end
  for _,e in ipairs(kind=="wp" and WaypointList or RouteList) do
    if e.n:lower()==d.n:lower() then
      if kind=="wp" then
        return eq(e.c,d.c) and (d.h==nil or tonumber(d.h)==tonumber(e.h))
      end
      local a,b=e.pts or {},d.pts or {}
      if #a~=#b then return false end
      for i=1,#a do
        if not eq(a[i].c,b[i].c) or (a[i].label or "")~=(b[i].label or "") then return false end
      end
      return true
    end
  end
  return false
end

-- A newer push of a name replaces that player's older one.
function SavePendingItem(item)
  if not databank then return end
  local key=item.type=="wp" and "pending_wps" or "pending_routes"
  local v=databank.getStringValue(key)
  local list=(v and v~="") and json.decode(v) or {}
  for i=#list,1,-1 do
    local e=list[i]
    if e.pid==item.pid and e.data and e.data.n and e.data.n:lower()==item.data.n:lower() then table.remove(list,i) end
  end
  table.insert(list,item)
  databank.setStringValue(key,json.encode(list))
end

-- Whitelisted pushes: queued under their own keys for the Admin PB, which adds
-- them by itself (see TakeApproved there). A newer push of a name replaces the older.
function SaveApprovedItem(item)
  if not databank then return end
  local key=item.type=="wp" and "approved_wps" or "approved_routes"
  local v=databank.getStringValue(key)
  local list=(v and v~="") and json.decode(v) or {}
  for i=#list,1,-1 do
    if list[i].data.n:lower()==item.data.n:lower() then table.remove(list,i) end
  end
  table.insert(list,{data=item.data,pname=item.pname})
  databank.setStringValue(key,json.encode(list))
end

-- One received item of the active push
function PushItem(kind,data)
  local ps=PendingSession
  local item={type=kind,data=data,from=ps.shipID,pname=ps.pname,pid=ps.pid}
  if not Unchanged(kind,data) then   -- a push sends everything: skip what the org already has
    if ps.ok then SaveApprovedItem(item)
    else
      SavePendingItem(item)
      if ps.queued==0 then emitter.send(OrgChannel,"<PushPending>"..ps.shipID) end
    end
    ps.queued=ps.queued+1
  end
  ps.received=ps.received+1; ps.t=system.getArkTime()
  if ps.received>=ps.count then
    system.print("[ORG-SYNC] Push complete from "..ps.pname..": "..ps.queued.." new or changed, "
      ..(ps.received-ps.queued).." unchanged"
      ..(ps.queued==0 and "" or ps.ok and " (the Admin PB adds them when it's on)" or " (waiting in PENDING)"))
    if ps.queued>0 and not IsWhitelisted(ps.pid) then
      system.print("[ORG-SYNC] To skip approval for them, type at the Admin PB:  addmember "..ps.pname)
    end
    PendingSession=nil; DrawScreen()
  end
end

-- ── AWP pads ─────────────────────────────────────────────────
-- Points of small work ships, on their own channel; message formats are in the AWP
-- part of base.lua. Both org boards change them on the shared databank, so each one
-- calls AwpLoad right before a change and AwpSave right after. A member's changes go
-- straight in; anyone else's wait in pending_awp. Keep in step with orgbase_admin.lua.
AwpWPs={}; AwpId=""
function AwpList() return AwpWPs end
function AwpLoad()
  local function jd(k) local v=databank and databank.getStringValue(k); return (v and v~="") and json.decode(v) or {} end
  AwpWPs=jd("awp_wps"); AwpPending=jd("pending_awp")
  AwpId=databank and databank.getStringValue("awp_id") or ""
  if AwpId=="" and databank then   -- names this list: see AwpReceive in base.lua
    AwpId=string.format("%d-%d",math.floor(system.getUtcTime()),construct and construct.getId() or 0)
    databank.setStringValue("awp_id",AwpId)
  end
  return AwpWPs
end
function AwpSave()
  if not databank then return end
  AwpSort()
  databank.setStringValue("awp_wps",json.encode(AwpWPs))
  databank.setStringValue("pending_awp",json.encode(AwpPending))
end
-- Would this change do anything? Tried on a copy.
function AwpChanges(d,s,near)
  local function str(l) local t={} for _,w in ipairs(l) do t[#t+1]=w.n.."|"..w.c.."|"..(w.by or "") end return table.concat(t,"\n") end
  local keep,copy=AwpWPs,{}
  for i,w in ipairs(keep) do copy[i]={n=w.n,c=w.c,h=w.h,by=w.by} end
  AwpWPs=copy; AwpApply(d,s,near); local changed=str(copy)~=str(keep); AwpWPs=keep
  return changed
end
function AwpName(by) return by and (by:gsub("#%w+$","")) or nil end
function AwpSort()   -- by name, with Pad-2 before Pad-10
  local function k(s) return (s:lower():gsub("%d+",function(d) return ("0"):rep(9-#d)..d end)) end
  table.sort(AwpList(),function(a,b) return k(a.n)<k(b.n) end)
end
function AwpTaken(name,except)
  for _,e in ipairs(AwpList()) do if e~=except and e.n:lower()==name:lower() then return true end end
  return false
end
-- One change from ship s. A point locked by another ship is left as it is.
function AwpApply(d,s,near)
  local L=AwpList()
  local function id(x) return x:match("#(%w+)$") or x end   -- construct id: survives renaming the ship
  local function other(e) return e.by and id(e.by)~=id(s) and not d.f end
  local e,at
  for i,w in ipairs(L) do if d.o and w.n:lower()==d.o:lower() then e,at=w,i end end
  if not e then for i,w in ipairs(L) do if w.c==d.c then e,at=w,i end end end
  if d.del then
    if e and not other(e) then table.remove(L,at) end
    return
  end
  if d.o then
    if not e or other(e) then return end      -- deleted here, or not this ship's to change
    if not AwpTaken(d.n,e) then e.n=d.n end
    e.by=d.lk and s or nil
    return
  end
  local p=ParsePos(d.c)
  if not e and p then                         -- same pad, saved by two ships
    for _,w in ipairs(L) do
      local q=ParsePos(w.c)
      if q and q.w==p.w and q.b==0 and p.b==0 and math.sqrt((p.x-q.x)^2+(p.y-q.y)^2+(p.z-q.z)^2)<=near then e=w end
    end
  end
  if e then
    if d.lk and not other(e) then e.by=s end
    return
  end
  local n=d.n
  if AwpTaken(n) then n=AutoName(n:match("^(.-)%-%d+$") or n,L) end   -- every ship starts at Pad-1
  table.insert(L,{n=n,c=d.c,h=tonumber(d.h),by=d.lk and s or d.by})
end
function AutoName(prefix,list)
  local i=1
  while true do
    local c=prefix.."-"..i; local taken=false
    for _,v in ipairs(list) do if v.n:lower()==c:lower() then taken=true;break end end
    if not taken then return c end; i=i+1
  end
end
function ParsePos(s)
  if not s or s=="" then return nil end
  local w,b,x,y,z=s:match("::pos{(%d+),(%d+),([-%.%d]+),([-%.%d]+),([-%.%d]+)}")
  if x then return {w=tonumber(w),b=tonumber(b),x=tonumber(x),y=tonumber(y),z=tonumber(z)} end
  return nil
end
AwpSess={}; AwpOut={}
function AwpChannel() return OrgChannel.."_AWP" end
function AwpSend(tag,t) table.insert(AwpOut,"<"..tag..">"..json.encode(t):gsub('"',"@@@")); unit.setTimer("awp_tick",0.2) end
function AwpReceive(message)
  if not emitter then return end
  local tag,raw=message:match("^<(Awp%a+)>(.*)$")
  if tag~="AwpReq" and tag~="AwpSet" then return end
  local ok,m=pcall(json.decode,((raw or ""):gsub("@@@",'"')))
  if not ok or type(m)~="table" or not m.s then return end
  if tag=="AwpReq" then
    AwpLoad()
    if m.id~=AwpId then AwpSend("AwpNew",{to=m.s,id=AwpId}) return end
    AwpSess[m.s]={k=m.k or 0,items={},seen={},near=tonumber(m.near) or 5,pid=tostring(m.pid or "0"),pname=m.p or "Unknown"}
  end
  local ss=AwpSess[m.s]; if not ss then return end
  if tag=="AwpSet" and not ss.seen[m.i] then ss.seen[m.i]=true; table.insert(ss.items,m) end
  if #ss.items<ss.k then return end
  -- everything is here: apply it or queue it, then answer with the whole list
  AwpSess[m.s]=nil
  LoadData(); AwpLoad(); NotePlayer("|pid:"..ss.pid.."|pname:"..ss.pname)
  local member,waiting=IsWhitelisted(ss.pid),0
  for i=#AwpPending,1,-1 do if AwpPending[i].from==m.s then table.remove(AwpPending,i) end end   -- this set is newer
  for _,d in ipairs(ss.items) do
    if d.c and (d.n or d.del) then
      if member then AwpApply(d,m.s,ss.near)
      elseif AwpChanges(d,m.s,ss.near) then
        waiting=waiting+1
        table.insert(AwpPending,{data=d,from=m.s,near=ss.near,pid=ss.pid,pname=ss.pname})
      end
    end
  end
  AwpSave()
  AwpSend("AwpCount",{to=m.s,k=#AwpWPs,pend=waiting})
  for _,w in ipairs(AwpWPs) do AwpSend("AwpPt",{n=w.n,c=w.c,h=w.h,by=w.by}) end
  AwpSend("AwpDone",{to=m.s})
  RequestCount=RequestCount+1; LastRequester=AwpName(m.s).." (AWP pads)"
  system.print("[ORG-SYNC] AWP sync: "..ss.pname.." on "..AwpName(m.s).."  "..ss.k.." changes"..(waiting>0 and ", "..waiting.." waiting in PENDING" or ""))
  DrawScreen()
end
function AwpTick()
  if Sending then return end
  local msg=table.remove(AwpOut,1)
  if msg then emitter.send(AwpChannel(),msg) else unit.stopTimer("awp_tick") end
end

function StartSend(requester, targetChannel)
  LoadData()
  local ch=targetChannel or OrgChannel
  SendQueue={}
  for _,wp in ipairs(WaypointList) do
    table.insert(SendQueue,{type="wp",   data={n=wp.n,c=wp.c,h=wp.h}, ch=ch})
  end
  for _,r in ipairs(RouteList) do
    table.insert(SendQueue,{type="route",data={n=r.n,pts=r.pts}, ch=ch})
  end
  -- Prepend header messages so they go through the same queued timer
  -- Count first, then the name: ships up to v2.3.4 forget the name when the count
  -- arrives, and would file everything under Personal.
  local n=#SendQueue
  table.insert(SendQueue,1,{type="hdr",msg="<OrgName>"..OrgName, ch=ch})
  table.insert(SendQueue,1,{type="hdr",msg="<SyncCount>"..n,     ch=ch})
  SendIndex=1; Sending=true
  RequestCount=RequestCount+1; LastRequester=requester
  unit.setTimer("send_tick",0.3)
  system.print("[ORG-SYNC] Serving "..(#SendQueue-2).." items to: "..requester.."  ch:"..ch)
  DrawScreen()
end

-- ── Screen ────────────────────────────────────────────────────
function DrawScreen()
  if not screen then return end
  screen.setRenderScript(BuildScreenScript())
end

function BuildScreenScript()
  local S={}
  local P=Palette
  local wlSize=0; for _ in pairs(Whitelist) do wlSize=wlSize+1 end
  S[1]=string.format([[
local OrgChannel=%q
local OrgName=%q
local WPCount=%d
local RTCount=%d
local ReqCount=%d
local DeniedCount=%d
local WLSize=%d
local LastReq=%q
local IsSending=%s
local VERSION=%q
local Ar,Ag,Ab=%f,%f,%f
local Bgr,Bgg,Bgb=%f,%f,%f
local Txr,Txg,Txb=%f,%f,%f
local Hdr,Hdg,Hdb=%f,%f,%f
local Str,Stg,Stb=%f,%f,%f
local Lnr,Lng,Lnb=%f,%f,%f
local PHr,PHg,PHb=%f,%f,%f
local FTr,FTg,FTb=%f,%f,%f
local Dmr,Dmg,Dmb=%f,%f,%f
]],
    OrgChannel, OrgName,
    #WaypointList, #RouteList,
    RequestCount, DeniedCount, wlSize,
    LastRequester, tostring(Sending), VERSION,
    P.ar,P.ag,P.ab,  P.bgr,P.bgg,P.bgb,
    P.txr,P.txg,P.txb,  P.hdr,P.hdg,P.hdb,
    P.str,P.stg,P.stb,  P.lnr,P.lng,P.lnb,
    P.phdr,P.phdg,P.phdb,  P.ftr,P.ftg,P.ftb,
    P.dmr,P.dmg,P.dmb)

  S[2]=[[
local Lbg=createLayer() local Lpnl=createLayer() local Lln=createLayer()
local Ltxt=createLayer() local Ltit=createLayer() local Lch=createLayer()
local Lst=createLayer()
local fBig=loadFont("Montserrat-Light",36) local fTit=loadFont("Montserrat-Light",22)
local fTxt=loadFont("Montserrat-Light",18) local fSm=loadFont("Montserrat-Light",14)
local ScrW,ScrH=1024,576
setDefaultFillColor(Ltxt,Shape_Text,Txr,Txg,Txb,1)
setDefaultFillColor(Ltit,Shape_Text,Hdr,Hdg,Hdb,1)
setDefaultFillColor(Lch, Shape_Text,Ar,Ag,Ab,1)
setDefaultFillColor(Lst, Shape_Text,Str,Stg,Stb,1)
setDefaultStrokeColor(Lln,Shape_Line,Lnr,Lng,Lnb,0.5)
setDefaultStrokeWidth(Lln,Shape_Line,1)
-- Background
setNextFillColor(Lbg,Bgr,Bgg,Bgb,1) addBox(Lbg,0,0,ScrW,ScrH)
-- Header bar
setNextFillColor(Lpnl,PHr,PHg,PHb,1) setNextStrokeColor(Lpnl,Lnr,Lng,Lnb,0.9)
setNextStrokeWidth(Lpnl,2) addBox(Lpnl,0,0,ScrW,48)
setNextTextAlign(Ltit,AlignH_Left,AlignV_Middle)
addText(Ltit,fTit,"◄ ORG BASE  [ SYNC ]  "..OrgName.." ►",12,24)
setNextTextAlign(Ltit,AlignH_Right,AlignV_Middle) addText(Ltit,fTit,VERSION,ScrW-12,24)
addLine(Lln,0,48,ScrW,48)
-- Central channel display
setNextFillColor(Lpnl,Bgr*1.5,Bgg*1.5,Bgb*3,0.85) setNextStrokeColor(Lpnl,Ar*0.6,Ag*0.6,Ab*0.6,0.6)
setNextStrokeWidth(Lpnl,1) addBoxRounded(Lpnl,60,72,ScrW-120,138,8)
setNextFillColor(Ltxt,Dmr,Dmg,Dmb,1) setNextTextAlign(Ltxt,AlignH_Center,AlignV_Middle)
addText(Ltxt,fTxt,"SET THIS CHANNEL ON YOUR SHIP OR BASE STATION",ScrW/2,106)
setNextTextAlign(Lch,AlignH_Center,AlignV_Middle) addText(Lch,fBig,OrgChannel,ScrW/2,172)
addLine(Lln,60,228,ScrW-60,228)
-- Stats row
local col1=ScrW*0.20 local col2=ScrW*0.45 local col3=ScrW*0.70 local rowY=290
setNextFillColor(Ltxt,Dmr,Dmg,Dmb,1) setNextTextAlign(Ltxt,AlignH_Center,AlignV_Middle)
addText(Ltxt,fSm,"WAYPOINTS",col1,rowY-16)
setNextTextAlign(Ltit,AlignH_Center,AlignV_Middle) addText(Ltit,fTit,tostring(WPCount),col1,rowY+14)
setNextFillColor(Ltxt,Dmr,Dmg,Dmb,1) setNextTextAlign(Ltxt,AlignH_Center,AlignV_Middle)
addText(Ltxt,fSm,"ROUTES",col2,rowY-16)
setNextTextAlign(Ltit,AlignH_Center,AlignV_Middle) addText(Ltit,fTit,tostring(RTCount),col2,rowY+14)
setNextFillColor(Ltxt,Dmr,Dmg,Dmb,1) setNextTextAlign(Ltxt,AlignH_Center,AlignV_Middle)
addText(Ltxt,fSm,"SYNCS SERVED",col3,rowY-16)
setNextTextAlign(Ltit,AlignH_Center,AlignV_Middle) addText(Ltit,fTit,tostring(ReqCount),col3,rowY+14)
-- Whitelist / denied row
local row2Y=rowY+60
local col4=ScrW*0.33 local col5=ScrW*0.67
setNextFillColor(Ltxt,Dmr,Dmg,Dmb,1) setNextTextAlign(Ltxt,AlignH_Center,AlignV_Middle)
addText(Ltxt,fSm,"WHITELISTED",col4,row2Y-16)
setNextTextAlign(Ltit,AlignH_Center,AlignV_Middle) addText(Ltit,fTit,tostring(WLSize),col4,row2Y+14)
setNextFillColor(Ltxt,Dmr,Dmg,Dmb,1) setNextTextAlign(Ltxt,AlignH_Center,AlignV_Middle)
addText(Ltxt,fSm,"DENIED",col5,row2Y-16)
local dc=DeniedCount>0 and 1 or 0.55
setNextFillColor(Ltit,1.0,dc*Hdg,0,1) setNextTextAlign(Ltit,AlignH_Center,AlignV_Middle)
addText(Ltit,fTit,tostring(DeniedCount),col5,row2Y+14)
-- Last requester / sending status
local statusY=390
if IsSending then
  setNextTextAlign(Lst,AlignH_Center,AlignV_Middle)
  addText(Lst,fTxt,"⟳  Syncing to: "..LastReq,ScrW/2,statusY)
else
  setNextFillColor(Ltxt,Dmr,Dmg,Dmb,1) setNextTextAlign(Ltxt,AlignH_Center,AlignV_Middle)
  addText(Ltxt,fSm,"Last sync: "..LastReq,ScrW/2,statusY)
end
-- First sync instruction
setNextFillColor(Ltxt,Dmr,Dmg,Dmb,1) setNextTextAlign(Ltxt,AlignH_Center,AlignV_Middle)
addText(Ltxt,fSm,"First time on a new ship? Type in LUA chat on the ship:",ScrW/2,ScrH-88)
setNextTextAlign(Lch,AlignH_Center,AlignV_Middle)
addText(Lch,fTxt,"firstsync "..OrgChannel,ScrW/2,ScrH-62)
-- Footer
addLine(Lln,0,ScrH-40,ScrW,ScrH-40)
setNextFillColor(Lpnl,FTr,FTg,FTb,0.95) addBox(Lpnl,0,ScrH-40,ScrW,40)
setNextFillColor(Ltxt,Dmr*0.8,Dmg*0.8,Dmb*0.5,1) setNextTextAlign(Ltxt,AlignH_Center,AlignV_Middle)
addText(Ltxt,fSm,"Read-only sync server  |  Channel managed by Org Admin PB",ScrW/2,ScrH-20)
requestAnimationFrame(2)
]]
  return table.concat(S)
end

-- ── Init ──────────────────────────────────────────────────────
LoadData()
ThemeSlots=LoadTheme()
Palette=DeriveTheme(ThemeSlots)
if screen   then screen.activate() end
if receiver then receiver.setChannelList({OrgChannel,AwpChannel()}) end
unit.setTimer("heartbeat",30)
system.print("=== Org Sync "..VERSION.." ===  "..OrgName.."  ch:"..OrgChannel)
system.print("WPs:"..#WaypointList.."  Routes:"..#RouteList)
DrawScreen()


--[[@
slot=-1
event=onStop()
args=
]]
system.print("[ORG-SYNC] Stopped. Served: "..tostring(RequestCount))
if screen then
  if not Palette then Palette=DeriveTheme(ThemeSlots or DefaultOrgTheme()) end
  local P=Palette
  screen.setRenderScript(string.format([[
local Lbg=createLayer() local Lt=createLayer()
local SW,SH=getResolution()
setNextFillColor(Lbg,%f,%f,%f,1) addBox(Lbg,0,0,SW,SH)
local fB=loadFont("Montserrat-Light",22) local fS=loadFont("Montserrat-Light",14)
setNextFillColor(Lt,%f,%f,%f,1) setNextTextAlign(Lt,AlignH_Center,AlignV_Middle)
addText(Lt,fB,"ORG SYNC",SW/2,SH/2-14)
setNextFillColor(Lt,%f,%f,%f,1) setNextTextAlign(Lt,AlignH_Center,AlignV_Middle)
addText(Lt,fS,"Offline — activate PB to start",SW/2,SH/2+14)
]], P.bgr,P.bgg,P.bgb, P.ar,P.ag,P.ab, P.txr*0.5,P.txg*0.5,P.txb*0.5))
end


--[[@
slot=-1
event=onTimer(tag)
args="send_tick"
]]
if not Sending then return end
if SendIndex>#SendQueue then
  local finCh=SendQueue[#SendQueue] and SendQueue[#SendQueue].ch or OrgChannel
  emitter.send(finCh,"<SyncComplete>")
  Sending=false
  FirstSyncTarget=nil
  system.print("[ORG-SYNC] Done ("..#SendQueue.." items)")
  DrawScreen(); return
end
local item=SendQueue[SendIndex]
local ch=item.ch or OrgChannel
if item.type=="hdr" then
  emitter.send(ch,item.msg)
elseif item.type=="wp" then
  emitter.send(ch,"<SyncWP>"..json.encode(item.data):gsub('"',"@@@"))
elseif item.type=="route" then
  emitter.send(ch,"<SyncRoute>"..json.encode(item.data):gsub('"',"@@@"))
end
SendIndex=SendIndex+1


--[[@
slot=-1
event=onTimer(tag)
args="awp_tick"
]]
AwpTick()


--[[@
slot=-1
event=onTimer(tag)
args="heartbeat"
]]
LoadData()
ThemeSlots=LoadTheme()
Palette=DeriveTheme(ThemeSlots)
if receiver then receiver.setChannelList({OrgChannel,AwpChannel()}) end
system.print("[ORG-SYNC] Alive  ch:"..OrgChannel.."  WPs:"..#WaypointList.."  Routes:"..#RouteList.."  Served:"..RequestCount)
DrawScreen()


--[[@
slot=*
event=onReceived(channel,message)
args=*,*
]]
if channel==AwpChannel() then AwpReceive(message); return end
if message:find("<RequestSync>",1,true) then
  NotePlayer(message)
  if Sending then return end
  local pid=ParsePID(message)
  local shipID=ParseShipID(message:gsub("<RequestSync>",""))
  local label=Whitelist[pid] and (shipID.." ["..Whitelist[pid].."]") or shipID
  StartSend(label)
end

if message:find("<PushAuth>",1,true) then
  NotePlayer(message)
  local pid=ParsePID(message)
  local pname=ParsePlayerName(message)
  local shipID=ParseShipID(message:gsub("<PushAuth>",""))
  local count=tonumber(message:match("|count:(%d+)")) or 0
  LoadData()  -- so someone just added with addmember counts right away
  local ok=IsWhitelisted(pid)
  local now=system.getArkTime()
  -- Items don't say who sent them. If another ship is still pushing, take both
  -- as one push, and only skip approval when both players are whitelisted.
  local cur=PendingSession
  if cur and cur.pid~=pid and now-cur.t<3 then
    ok=ok and cur.ok
    count=count+cur.count-cur.received
  end
  PendingSession={pid=pid,pname=pname,shipID=shipID,count=count,received=0,queued=0,ok=ok,t=now}
  if ok then
    system.print("[ORG-SYNC] PUSH OK (whitelisted): "..pname.." on "..shipID.."  items:"..count)
  else
    system.print("[ORG-SYNC] PUSH (needs approval): "..pname.." on "..shipID.."  items:"..count)
    DrawScreen()
  end
end

if message:find("<PushWP>",1,true) then
  if PendingSession then
    local raw=message:gsub("<PushWP>",""):gsub("@@@",'"')
    local ok,wp=pcall(json.decode,raw)
    if ok and wp and wp.n and wp.c then PushItem("wp",wp) end
  end
end

if message:find("<PushRoute>",1,true) then
  if PendingSession then
    local raw=message:gsub("<PushRoute>",""):gsub("@@@",'"')
    local ok,r=pcall(json.decode,raw)
    if ok and r and r.n then PushItem("route",r) end
  end
end



