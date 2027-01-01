-- NAVIGATOR SETUP GUIDE - screen script (render script, runs on the screen itself)
-- Paste straight into a screen (edit its content, choose Lua, paste), or let the guide
-- board load it. Tab, page and version live in globals, which the screen keeps between
-- frames, so nothing has to come from a board.
if not Page then Tab=1 Page=1 Ver="screen" Wraps={} end

local RW,RH=getResolution()
local S=math.min(RW/1024,RH/613)
local OX,OY=(RW-1024*S)/2,(RH-613*S)/2
local cx,cy=getCursor()
cx,cy=(cx-OX)/S,(cy-OY)/S
local released=getCursorReleased()

local Lb,Lp,Ln,Lt=createLayer(),createLayer(),createLayer(),createLayer()
local function font(n,s) return loadFont(n,math.max(8,math.floor(s*S+0.5))) end
local F={
  h1=font("Montserrat-Bold",30), h2=font("Montserrat-Bold",19),
  body=font("Montserrat",20),    small=font("Montserrat",16),
  code=font("RobotoMono",16),
}
local C={
  bg={0.015,0.025,0.045}, panel={0.04,0.07,0.11}, line={0.12,0.30,0.42},
  accent={0.20,0.75,1.0}, text={0.88,0.92,0.95}, dim={0.52,0.62,0.70},
  sel={0.06,0.22,0.33},   good={0.35,0.90,0.50}, goodbg={0.03,0.13,0.08},
  warn={1.0,0.72,0.25},   black={0.01,0.015,0.025},
}
local X,W=286,712                      -- content column
local HW=(W-20)/2                      -- half of it
local X2=X+HW+20
local isScr=Ver=="screen"

-- ── Drawing helpers (positions are on a 1024 x 613 page) ──
local function box(x,y,w,h,fill,edge,r)
  setNextFillColor(Lp,fill[1],fill[2],fill[3],1)
  setNextStrokeColor(Lp,(edge or fill)[1],(edge or fill)[2],(edge or fill)[3],1)
  setNextStrokeWidth(Lp,edge and 1.5*S or 0)
  addBoxRounded(Lp,OX+x*S,OY+y*S,w*S,h*S,(r or 5)*S)
end
local function line(x1,y1,x2,y2,c,w)
  setNextStrokeColor(Ln,c[1],c[2],c[3],1) setNextStrokeWidth(Ln,(w or 2)*S)
  addLine(Ln,OX+x1*S,OY+y1*S,OX+x2*S,OY+y2*S)
end
local function text(f,s,x,y,c,ah)
  setNextFillColor(Lt,c[1],c[2],c[3],1)
  setNextTextAlign(Lt,ah or AlignH_Left,AlignV_Middle)
  addText(Lt,F[f],s,OX+x*S,OY+y*S)
end
-- Word wrap, measured once per text and then remembered.
local function wrap(f,s,w)
  local key=f..w..s
  if Wraps[key] then return Wraps[key] end
  local out,cur={},""
  for word in s:gmatch("%S+") do
    local try=cur=="" and word or cur.." "..word
    if cur~="" and getTextBounds(F[f],try)>w*S then out[#out+1]=cur cur=word else cur=try end
  end
  out[#out+1]=cur
  Wraps[key]=out
  return out
end
-- Draws wrapped text with its first line centred on y; returns the y for what comes next.
local function para(f,s,x,y,w,c,lh)
  for _,l in ipairs(wrap(f,s,w)) do text(f,l,x,y,c) y=y+(lh or 27) end
  return y
end
local function intro(s) return para("body",s,X,122,W,C.text) end
local function note(s,y,c) return para("small",s,X,y,W,c or C.dim,22) end
local function hit(x,y,w,h) return cx>=x and cx<=x+w and cy>=y and cy<=y+h end
local function button(label,x,y,w,h,on)
  local hov=on and hit(x,y,w,h)
  box(x,y,w,h,hov and C.sel or C.panel,on and C.accent or C.line)
  text("h2",label,x+w/2,y+h/2,on and C.text or C.line,AlignH_Center)
  return hov and released
end
-- Numbered steps. An item is a text, or {text, what to type or look for}.
local function numbered(items,y)
  for i,it in ipairs(items) do
    local s,code=it,nil
    if type(it)=="table" then s,code=it[1],it[2] end
    text("h2",i..".",X,y,C.accent)
    y=para("body",s,X+32,y,W-32,C.text)
    if code then
      box(X+32,y-11,W-32,32,C.black,C.line)
      text("code",code,X+44,y+5,C.good)
      y=y+38
    end
    y=y+8
  end
  return y
end
-- Rows of "what to type" and what it does.
local function commands(rows,y,cw)
  cw=cw or 300
  for _,r in ipairs(rows) do
    box(X,y,cw,34,C.black,C.line)
    text("code",r[1],X+12,y+17,C.good)
    text("small",r[2],X+cw+16,y+17,C.text)
    y=y+41
  end
  return y
end
local function rows(items,y)
  for _,b in ipairs(items) do
    box(X,y,W,54,C.panel,C.line)
    text("h2",b[1],X+18,y+27,C.accent) text("body",b[2],X+176,y+27,C.text)
    y=y+62
  end
  return y
end
local function part(label,sub,x,y,w,h,c)
  box(x,y,w,h,C.panel,c or C.accent)
  if sub then
    text("h2",label,x+w/2,y+h/2-11,C.text,AlignH_Center)
    text("small",sub,x+w/2,y+h/2+13,C.dim,AlignH_Center)
  else text("h2",label,x+w/2,y+h/2,C.text,AlignH_Center) end
end
local function board(label,x,y,w,h)
  box(x,y,w,h,C.sel,C.accent)
  text("h2",label,x+w/2,y+h/2-11,C.text,AlignH_Center)
  text("small","programming board",x+w/2,y+h/2+13,C.dim,AlignH_Center)
end
local function parts(ps)
  for i,p in ipairs(ps) do
    part(p[1],p[2],X+((i-1)%2)*(HW+20),152+((i-1)//2)*82,HW,70,p[3])
  end
end
-- One board in the middle, parts at its sides: {label, note, side, row, color}
local function linkMap(name,ps)
  local bx,by,bw,bh=X+256,256,200,74
  for _,p in ipairs(ps) do
    local left=p[3]=="L"
    local x,y=left and X or X+W-190,90+p[4]*86
    line(left and x+190 or x,y+31,left and bx or bx+bw,by+bh/2,p[5] or C.accent)
    part(p[1],p[2],x,y,190,62,p[5])
  end
  board(name,bx,by,bw,bh)
end
-- QR code for https://github.com/ToobsTube/DU-Starmap-Navigator, one number per row,
-- leftmost square in the highest bit. If the address changes, make a new one.
local QR={
  0x1fd74c7f,0x104d8e41,0x1745d55d,0x17418b5d,0x174b5a5d,0x10470541,0x1fd5557f,0x178000,
  0x1b4c7041,0xcba22b6,0x1ac66934,0x1f0c0de9,0x2496261,0x61a727f,0x1bf9e3d5,0xc903235,
  0x14c63388,0x1a948e16,0x18662619,0x1835d64c,0x1de159fe,0x1a7518,0x1fce7b58,0x10484b13,
  0x175f27fb,0x17529c83,0x174479b7,0x1059406d,0x1fddab50}
-- Whole-pixel squares, or thin gaps show between them and phones can't read it.
local function qrCode(x,y,size)
  local n=#QR
  local m=math.max(1,math.floor(size*S/(n+8)))      -- 4 squares of white border all round
  local px,py=math.floor(OX+x*S),math.floor(OY+y*S)
  setNextFillColor(Lp,0.9,0.9,0.9,1) addBox(Lp,px,py,m*(n+8),m*(n+8))
  for r=1,n do
    local c=0
    while c<n do
      local from=c
      while c<n and (QR[r]>>(n-1-c))&1==1 do c=c+1 end
      if c>from then
        setNextFillColor(Ln,0,0,0,1) addBox(Ln,px+(from+4)*m,py+(r+3)*m,(c-from)*m,m)
      end
      c=c+1
    end
  end
end
local PASTE="Right-click the board, then Advanced > Paste Lua configuration from clipboard."
local function install(col,file)
  box(X,104,HW,344,C.panel,C.line) box(X2,104,HW,344,C.panel,C.line)
  text("h2","SCRIPTREPO (CG server)",X+16,128,C.accent)
  text("h2","FILE (any server)",X2+16,128,C.accent)
  local function list(items,x)
    local y=162
    for i,it in ipairs(items) do
      text("small",i..".",x+16,y,C.accent)
      if type(it)=="table" then
        y=para("small",it[1],x+38,y,HW-52,C.text,22)
        for j=2,#it do text("code",it[j],x+38,y,C.warn) y=y+22 end
        y=y+8
      else y=para("small",it,x+38,y,HW-52,C.text,22)+8 end
    end
  end
  list({"Open ScriptRepo and go to the PUBLIC tab.",{"Pick this collection:","toobstube/",col},"Click COPY JSON.",PASTE},X)
  list({{"Download the ZIP from Releases at:","github.com/ToobsTube/","DU-Starmap-Navigator"},
    "Unzip it and open the .txt with "..file.." in its name.","Copy all of the text.",PASTE},X2)
end

-- ── The tabs. Each returns its steps: t = title, s = name in the list,
--    done = the green box (left out when nil), draw = the page ──
local function ShipTab() local steps={
  { s="What it does", t="What Navigator does", head="WHERE THIS ENDS",
    done=isScr and "By step 7, Navigator will be running on your ship." or "By step 8, Navigator will be running on your ship.",
    draw=function()
      local y=intro("Navigator remembers your places and puts the one you pick on your DU map.")+14
      y=rows({
        {"WAYPOINTS","Save any spot and find it again later."},
        {"ROUTES","Line up several stops and step through them."},
        {"MARKERS","See your saved places floating in the world."},
        {"SYNC","Share places between your ships and your base."}},y)
      note("Navigator doesn't fly the ship. You fly, or a flight script such as Helmsman does.",y+16)
    end },
  { s="Pick a version", t="Pick your version",
    done=isScr and "The SCREEN version picked. The guide now matches it." or "The NO SCREEN version picked. The guide now matches it.",
    draw=function()
      intro("Click the one you want. Both can do the same job and share the same bases.")
      for i,v in ipairs({
        {"screen","SCREEN",{"Click everything with the mouse","on a screen in your ship.","","Best with room for a screen","near your seat."}},
        {"noscreen","NO SCREEN",{"A menu on your heads-up display,","worked with Alt + arrow keys.","","Best for small ships."}},
      }) do
        local x,y=X+(i-1)*(HW+20),186
        local on,hov=Ver==v[1],hit(x,y,HW,250)
        box(x,y,HW,250,(on or hov) and C.sel or C.panel,on and C.accent or C.line)
        text("h1",v[2],x+HW/2,y+38,on and C.accent or C.text,AlignH_Center)
        for j,l in ipairs(v[3]) do text("small",l,x+HW/2,y+60+j*24,C.text,AlignH_Center) end
        text("h2",on and "PICKED" or "CLICK TO PICK",x+HW/2,y+224,on and C.good or C.dim,AlignH_Center)
        if hov and released then Ver=v[1] end
      end
    end },
  { s="Place the parts", t="Place the parts on your ship",
    done=isScr and "5 parts on your ship." or "4 parts on your ship, plus the screen if you want one.",
    draw=function()
      intro("Put these parts on your ship.")
      parts({{"PROGRAMMING BOARD","runs Navigator"},{"DATABANK","remembers your places"},
        {"RECEIVER","hears your base"},{"EMITTER","talks to your base"},
        isScr and {"SCREEN","shows Navigator"} or {"SCREEN","optional, for themes",C.warn}})
      if not isScr then
        para("small","Lets you change the menu's colors with the mouse. Everything else works without it.",X2+18,329,HW-20,C.text,22)
      end
      note("Already use a flight script? Leave its databank where it is. You can link that one too, in step "..(isScr and 5 or 6)..".",416)
    end },
  { s="Install", t="Put Navigator on the board",
    done="Navigator on the board. Leave it off for now.",
    draw=function() install(isScr and "navigator_screen" or "navigator_noscreen",isScr and "Ship_Screen" or "Ship_NoScreen") end },
  { s="Link the parts", t="Link the parts to the board",
    done="Every part linked to the board.",
    draw=function()
      intro("Link each part to the board. Any slot works, but link Navigator's own databank first.")
      linkMap("NAVIGATOR",{
        {"DATABANK","link this first","L",1,C.good},{"RECEIVER",nil,"L",2},{"EMITTER",nil,"L",3},
        {"SCREEN",not isScr and "optional, for themes" or nil,"R",1,not isScr and C.warn or nil},
        {"2ND DATABANK","optional, link it last","R",3,C.warn}})
      note("The 2nd databank is the one your flight script uses. Put \"flight\" in its name so Navigator can tell the two apart.",434)
    end },
  { s="From Arch or Saga?", t="Coming from Arch or Saga?", head="ONCE YOU'VE IMPORTED",
    done="Your old places are in Navigator's own lists, on its own databank.",
    draw=function()
      local y=intro("Bring your places over BEFORE you clear the old script's databank. Clearing it erases them. New to both? Skip this step.")+4
      y=numbered({"Link the old script's databank to Navigator's board.",
        {"Turn Navigator on (next step), then type the one you need:","importarch    or    importsaga"},
        "Check that your places are in Navigator's lists.",
        "Switching to Helmsman? Now clear the old databank."},y)
      y=note("To clear it: pick the databank up, then right-click it in your inventory and choose Clear. Put it back and link it to your seat and to Navigator.",y,C.text)+6
      note("Clear only the old script's databank. Navigator's own one holds the places you just imported.",y,C.warn)
    end },
  { s="Turn it on", t="Turn it on",
    done=isScr and "Navigator's lists on your screen. You're ready to fly!"
      or "Navigator's menu on your display. You're ready to fly!",
    draw=function()
      intro("Turn on the board and open the Lua tab in chat. Look for lines like these:")
      box(X,170,W,96,C.black,C.line)
      text("code","[NAV] slot1=databank  slot2=receiver  slot3=emitter"..(isScr and "  slot4=screen" or ""),X+14,196,C.good)
      text("code","=== Navigator v...",X+14,238,C.good)
      note("Your slot numbers may be different. That's fine.",288)
      text("h2","NOT RIGHT?",X,326,C.warn)
      local y=note("A part is missing from the list: link it to the board, then turn the board off and on.",352,C.text)+4
      y=note("It says \"unrecognized\": that slot has the wrong kind of part.",y,C.text)+4
      y=note(isScr and "More problems and fixes are on the HELP tab." or "No menu? Press Left Shift. It shows and hides the menu. Menu won't move? Sit in your seat, hold Alt, and check the keys from step 3.",y,C.text)+4
      note("Coming from Arch or Saga? Type the import command from step "..(isScr and 6 or 7).." now.",y,C.warn)
    end },
}
  if not isScr then table.insert(steps,3,{ s="Set up the keys", t="Set up the arrow keys",
    done="Your arrow keys set for these four controls.",
    draw=function()
      local y=intro("The menu uses DU's piloting controls, so put those on your arrow keys. You only do this once.")+4
      y=numbered({"Press Esc and open the controls settings.","Find the PILOTING section.","Set these four controls:"},y)-8
      for i,k in ipairs({{"Ascend","Up arrow"},{"Descend","Down arrow"},{"Strafe left","Left arrow"},{"Strafe right","Right arrow"}}) do
        local x,ky=X+32+((i-1)%2)*340,y+((i-1)//2)*42
        box(x,ky,326,34,C.black,C.line)
        text("small",k[1],x+14,ky+17,C.text) text("h2",k[2],x+312,ky+17,C.good,AlignH_Right)
      end
      y=note("Once Navigator is running, you'll hold Alt and press these to use the menu.",y+106,C.text)+6
      note("Prefer your old keys? Alt + whatever you have on those four controls works too.",y)
    end }) end
  return steps
end

local function UseTab() return {
  { s="Save a place", t="Save a place",
    done="Your place in the waypoint list.",
    draw=function()
      local y
      if isScr then
        y=numbered({"Go to the place you want to save.",
          "Click MARK WP. It's saved with an automatic name.",
          "Click the new waypoint in the list, then click RENAME.",
          "Type the new name in Lua chat and press Enter."},122)
      else
        y=numbered({"Go to the place you want to save.",
          {"Type this in Lua chat, with your own name for it:","add Home"}},122)
        y=note("Or use the menu: SETTINGS > Mark WP Here saves it with an automatic name.",y+4,C.text)
      end
      text("h2","ALREADY HAVE THE COORDINATES?",X,y+22,C.accent)
      para("body","Type add, a name, then paste the position:",X,y+50,W,C.text)
      box(X,y+70,W,34,C.black,C.line)
      text("code","add Mine ::pos{0,2,35.1,104.2,88.5}",X+12,y+87,C.good)
    end },
  { s="Fly to it", t="Fly to a saved place",
    done="Your place marked as the destination on your DU map.",
    draw=function()
      local y
      if isScr then
        y=numbered({"Click a waypoint in the list on the left.","Click NAV WP.",
          "Follow the marker in your view.","Click CLEAR NAV if you change your mind."},122)
        y=note("Planets and moons: open the ATLAS tab, click one, then NAVIGATE TO BODY.",y+14,C.text)+8
      else
        y=numbered({"Hold Alt and press Up or Down to reach WP.","Alt + Right opens the list.",
          "Alt + Up or Down picks a place. Alt + Right starts it.","Follow the marker in your view."},122)
        y=note("Changed your mind? Pick SETTINGS > Clear Navigation.",y+14,C.text)+8
        y=note("Planets and moons are in the ATLAS section, and work the same way.",y,C.text)+8
      end
      note("After a restart your last place shows as (saved). Pick it again to put it back on the map.",y)
    end },
  { s="Find a place", t="Find a place in a long list",
    done="The place you want, without scrolling for it.",
    draw=function()
      local y
      if isScr then
        y=numbered({"Click SETTINGS, then SEARCH.",
          {"Type part of the name in Lua chat and press Enter:","mine"},
          "Click CLEAR SEARCH to see everything again."},122)+10
        text("h2","CLOSEST PLACES FIRST",X,y,C.accent)
        y=para("body","In SETTINGS, click SORT: BY NAME. It changes to SORT: NEAREST. Click it again to go back.",X,y+30,W,C.text)+12
      else
        intro("Type these in Lua chat. Part of a name is enough:")
        y=commands({{"search mine","shows only places with \"mine\" in the name"},
          {"search","shows everything again"},{"sort near","puts the closest places first"},
          {"sort name","goes back to A-Z"}},152,200)+20
        y=note("You can also change the order with SETTINGS > Sort Lists.",y,C.text)+8
      end
      note("Search looks in your waypoints, routes, org places and the atlas. It opens a list that has a match.",y)
    end },
  { s="Build a route", t="Build a route",
    done="A route you can step through, one stop at a time.",
    draw=function()
      if isScr then
        numbered({"Click NEW ROUTE, then type a name in Lua chat.",
          "Click your new route in the middle list.",
          "Click ADD STOP, then click waypoints in the order you'll visit them.",
          "Click DONE ADDING.","Click NAV ROUTE to start at stop 1.",
          "At each stop, click NEXT STOP for the next one."},122)
      else
        intro("Type these in Lua chat, using your own names:")
        local y=commands({{"newroute Ore Run","makes the route"},
          {"addstop Ore Run > Home; Mine","adds saved places as stops, in order"},
          {"nav Ore Run","starts at stop 1"},{"next","goes on to the next stop"},
          {"prev","goes back one stop"}},152,330)
        note("You can also start a route from the ROUTES section, and use Next Stop and Prev Stop in SETTINGS.",y+20,C.text)
      end
    end },
  { s="World markers", t="See your places as you fly",
    done="Markers floating over your saved places.",
    draw=function()
      intro(isScr and "Click SETTINGS, then WORLD MARKERS. Or type this in Lua chat:"
        or "Pick SETTINGS > World Markers. Or type this in Lua chat:")
      local y=commands({{"markers on","shows them"},{"markers off","hides them"},
        {"markers count 20","shows more (it starts at the nearest 10)"}},146,220)+8
      local function dot(yy,round)
        setNextFillColor(Lp,(round and C.accent or C.warn)[1],(round and C.accent or C.warn)[2],(round and C.accent or C.warn)[3],1)
        local px,py,r=OX+(X+14)*S,OY+yy*S,9*S
        if round then addCircle(Lp,px,py,r) else addQuad(Lp,px,py-r,px+r,py,px,py+r,px-r,py) end
      end
      dot(y+10,true)  text("body","A round dot is a saved waypoint.",X+38,y+10,C.text)
      dot(y+42,false) text("body","An orange diamond is the first stop of a route.",X+38,y+42,C.text)
      y=note("Look toward a marker to see its name and distance.",y+80,C.text)+6
      note("They're only for looking at. Places within 50 m, and the one you're flying to, don't get a marker.",y)
    end },
  { s="Flight scripts", t="Send places to your flight script",
    done="Your flight script getting each place you pick.",
    draw=function()
      local y=numbered({"Link the databank your seat uses to Navigator's board.",
        {"Turn Navigator off and on, and look for this in Lua chat:","[NAV] Flight-script bank=OK"}},122)+8
      rows({{"HELMSMAN","Ready to go once that databank is linked."},
        {"ARCH HUD","Also needs a small file from the release ZIP."},
        {"SAGA","Use the Saga file from the release ZIP on your seat."}},y-14)
      note("The Arch and Saga steps are in the INSTRUCTIONS file in that ZIP.",y+186)
    end },
  isScr and { s="AWP mode", t="Big buttons for a work ship (optional)",
    done="A button for each pad your work ship uses.",
    draw=function()
      local y=intro("An AWP is a small work ship for getting around your base. AWP mode gives it big buttons.")+4
      y=numbered({"Click SETTINGS, then AWP MODE.",
        "Park on a pad and tap SAVE HERE.",
        "Tap a pad to set it as your destination.",
        "Tap its padlock to lock it to this ship.",
        "Tap SYNC to share pads with your other AWP ships."},y)
      note("Pads are kept apart from your waypoints, so regular ships never get them. To SYNC, the base needs v2.4.0 too. ScriptRepo boards from before v2.4.0: click COPY JSON and paste again first.",y+6)
    end }
  or { s="Move the menu", t="Move the menu",
    done="The menu where you want it, opening the way you like.",
    draw=function()
      intro("Type these in Lua chat. 13 15 means 13% across, 15% down:")
      local y=commands({{"hudpos 13 15","puts it back where it started"},
        {"hudpos 78 15","puts it on the right side"},
        {"hudside left","always opens to the left"},{"hudside auto","goes by where the menu is"}},152,220)+14
      y=note("On the right half of your screen, the menu opens to the left.",y,C.text)+8
      note("Then the keys swap too: Alt + Left goes in, and Alt + Right goes back. The arrows in the menu show which way.",y,C.warn)
    end },
} end

local function BaseTab() return {
  { s="What it's for", t="What a base is for", head="WHERE THIS ENDS",
    done="By step 6, your ship and base will share the same places.",
    draw=function()
      local y=intro("A base board keeps a main copy of your places. Any ship you fly can get them from there.")+14
      y=rows({{"SYNC","Your ship gets the places saved at the base."},
        {"PUSH","Your ship sends its places to the base."},
        {"EDIT","Add and change places on the base's own screen."}},y)
      note("You don't need a base to use Navigator. It helps most if you fly more than one ship.",y+16)
    end },
  { s="Place the parts", t="Place the parts at your base",
    done="5 parts at your base.",
    draw=function()
      intro("Put these parts at your base.")
      parts({{"PROGRAMMING BOARD","runs the base"},{"DATABANK","keeps the main copy"},
        {"RECEIVER","hears your ships"},{"EMITTER","answers your ships"},{"SCREEN","shows and edits your places"}})
    end },
  { s="Install", t="Put Navigator Base on the board",
    done="Navigator Base on the board. Leave it off for now.",
    draw=function() install("navigator_base","Navigator_Base") end },
  { s="Link the parts", t="Link the parts to the board",
    done="All 4 parts linked to the base board.",
    draw=function()
      intro("Link each part to the board. Any slot and any order works.")
      linkMap("BASE",{{"DATABANK",nil,"L",1},{"SCREEN",nil,"L",3},{"RECEIVER",nil,"R",1},{"EMITTER",nil,"R",3}})
    end },
  { s="Match the channel", t="Turn it on and match the channel",
    done="The same BaseChannel on the base and on your ship.",
    draw=function()
      local y=intro("Turn on the base board. Its screen should show tabs for waypoints and routes.")+12
      y=para("body","Your ship finds the base by its channel name. Both start out as NavBase, so they already match.",X,y,W,C.text)+18
      text("h2","USE YOUR OWN CHANNEL NAME",X,y,C.accent)
      y=note("Anyone in range who is still on NavBase could sync with your base. To change the name, do this on the base AND on every ship:",y+28,C.text)+10
      numbered({"Right-click the board and choose Edit LUA Parameters.",
        "Change BaseChannel to a name of your own."},y)
    end },
  { s="Sync your ship", t="Sync your ship",
    done="\"Sync done\" on your ship, and the base's places in its list.",
    draw=function()
      local y=intro("Keep the base board on, and have your ship nearby with its board on. On the ship, type this in Lua chat:")+4
      y=commands({{"sync","gets the base's places"},{"push","sends your ship's places to the base"}},y,160)+22
      y=para("body",isScr and "Or click SETTINGS, then SYNC FROM BASE or PUSH TO BASE."
        or "Or pick SETTINGS > Sync from Base or Push to Base.",X,y,W,C.text)+12
      note("Locked waypoints aren't pushed or changed by a sync. Lock one with: lock NAME",y)
    end },
  { s="Who can sync", t="Choose who can sync (optional)",
    done="Only the people you allow getting your places.",
    draw=function()
      local y=intro("The list starts empty, which lets anyone on your channel sync. To limit it, type these in Lua chat at the base:")+4
      y=commands({{"allow PlayerName","lets in every ship that player flies"},
        {"deny PlayerName","takes a name off the list"},{"allowlist","shows who is allowed"}},y,250)+22
      note("Add yourself first. Once the list has one name on it, everyone else is kept out.",y,C.warn)
    end },
} end

local function OrgTab() return {
  { s="How it works", t="How an org base works", head="WHERE THIS ENDS",
    done="By step 6, members will get the org's places on their ships.",
    draw=function()
      local y=intro("An org base shares one set of places with all your members. It uses two boards and one shared databank.")+14
      y=rows({{"ADMIN","For leaders. Add, change and remove places."},
        {"SYNC","For members. Sends the places to their ships."}},y)
      note("Give members the right to use the Sync board only. It can't change the org's saved places.",y+18,C.text)
    end },
  { s="Place the parts", t="Place the parts at the org base",
    done="7 parts at your org base, counting both boards and both screens.",
    draw=function()
      intro("Put these parts at your org base.")
      parts({{"2 PROGRAMMING BOARDS","one Admin, one Sync"},{"2 SCREENS","one for each board"},
        {"1 DATABANK","shared by both boards"},{"1 RECEIVER","hears members' ships"},{"1 EMITTER","answers members' ships"}})
    end },
  { s="Install", t="Install both boards",
    done="Admin on one board and Sync on the other. Leave both off.",
    draw=function()
      intro("Do this once for each board. Rename the boards so you can tell them apart.")
      for i,b in ipairs({{"ADMIN BOARD","navigator_orgbase_admin","OrgBase_Admin"},{"SYNC BOARD","navigator_orgbase_sync","OrgBase_Sync"}}) do
        local x=X+(i-1)*(HW+20)
        box(x,176,HW,150,C.panel,C.line)
        text("h2",b[1],x+16,200,C.accent)
        text("small","ScriptRepo collection by toobstube:",x+16,228,C.dim) text("code",b[2],x+16,250,C.warn)
        text("small","Or the .txt in the release ZIP with:",x+16,280,C.dim) text("code",b[3],x+16,302,C.warn)
      end
      local y=note("ScriptRepo: PUBLIC tab, pick the collection, COPY JSON. File: open the .txt and copy all of it.",354,C.text)+8
      note("Then: "..PASTE,y,C.text)
    end },
  { s="Link the parts", t="Link both boards",
    done="Both boards linked to the SAME databank.",
    draw=function()
      intro("Both boards link to the same databank. Each has its own screen. Any slot works.")
      local ax,sx,by=X,X+W-210,250
      line(ax+210,by+37,X+W/2-80,by+37,C.good) line(X+W/2+80,by+37,sx,by+37,C.good)
      line(ax+105,by,ax+105,226,C.accent) line(sx+105,by,sx+105,226,C.accent)
      line(sx+50,by+74,sx-60,376,C.accent) line(sx+130,by+74,sx+120,376,C.accent)
      board("ADMIN",ax,by,210,74) board("SYNC",sx,by,210,74)
      part("DATABANK","shared",X+W/2-80,by+6,160,62,C.good)
      part("SCREEN",nil,ax,178,210,48) part("SCREEN",nil,sx,178,210,48)
      part("RECEIVER",nil,sx-150,376,170,48) part("EMITTER",nil,sx+40,376,170,48)
    end },
  { s="Name it, turn it on", t="Name your org and turn it on",
    done="Your org's name and channel on the Sync board's screen.",
    draw=function()
      numbered({"Right-click the ADMIN board and choose Edit LUA Parameters.",
        "Set OrgName to your org's name.",
        "Set OrgChannel to a channel name of your own, such as NavAlliance.",
        "Turn on the ADMIN board first. It saves both names for the Sync board.",
        "Turn on the SYNC board."},122)
    end },
  { s="Connect a ship", t="Connect each member's ship",
    done="The org's places on the ship, under the org's name.",
    draw=function()
      local y=numbered({"Bring the ship near the org base, with the Sync board on.",
        {"On the ship, type this in Lua chat, with the channel from the Sync screen:","firstsync NavAlliance"}},122)+4
      y=para("body",isScr and "You only do that once. To update later, open the org's tab and type:"
        or "You only do that once. To update later, open the org in the ORG section and type:",X,y,W,C.text)-4
      y=commands({{"orgsync","gets the org's newest places"},{"orgpush","sends your org places to the leaders"}},y,160)+18
      note("Pushed places wait in the Admin board's PENDING tab. To skip that for people you trust, type addmember NAME at the Admin board.",y)
    end },
} end

local function HelpTab() return {
  { s="Part not found", t="A part isn't found",
    draw=function()
      local y=intro("When it starts, every board lists what it found in Lua chat, like this:")+2
      box(X,y,W,34,C.black,C.line) text("code","[NAV] slot1=databank  slot2=receiver  slot3=emitter",X+12,y+17,C.good)
      y=y+64
      text("h2","A PART IS MISSING",X,y,C.accent)
      y=para("body","Link it to the board, then turn the board off and on.",X,y+30,W,C.text)+16
      text("h2","IT SAYS \"UNRECOGNIZED\"",X,y,C.accent)
      y=para("body","That slot has a part Navigator can't use. Check what's linked there.",X,y+30,W,C.text)+16
      text("h2","NO START-UP LINES AT ALL",X,y,C.accent)
      para("body","A board started by a switch can't print to chat. Turn it on by hand to see them.",X,y+30,W,C.text)
    end },
  { s="Places missing", t="Your places are missing",
    draw=function()
      local y=intro("If your ship has two databanks, Navigator may have mixed them up. The start-up line shows which is which:")+2
      box(X,y,W,34,C.black,C.line) text("code","[NAV] slot1=databank  ...  slot5=navdatabank",X+12,y+17,C.good)
      y=y+58
      y=note("\"databank\" is Navigator's own. \"navdatabank\" is your flight script's.",y,C.text)+18
      text("h2","IF THEY'RE SWAPPED",X,y,C.accent)
      numbered({"Rename the flight script's databank so its name has \"flight\" in it.","Turn the Navigator board off and on."},y+32)
    end },
  { s="Sync doesn't work", t="Sync doesn't work",
    draw=function()
      local y=intro("Check these, in this order:")+8
      y=numbered({"Is the base board on?","Is the ship close to the base?",
        "Is BaseChannel spelled exactly the same on both boards?",
        "Are a receiver and an emitter linked on the ship AND at the base?",
        "Does the base's chat say \"Sync denied\"? Then add that player there:"},y)
      commands({{"allow PlayerName","type this at the base"}},y-4,250)
      note("Org base: use the exact channel shown on the Sync board's screen.",y+62)
    end },
  { s="No markers", t="Markers don't show",
    draw=function()
      local y=commands({{"markers on","they stay off until you turn them on"},
        {"markers test","prints a check to Lua chat"},
        {"markers rate 15","if your game slows down with them on"}},112,220)+24
      y=para("body","These places never get a marker:",X,y,W,C.text)
      y=note("- places within 50 m of you",y,C.text) y=note("- the place you're flying to, because DU already marks it",y,C.text)
      y=note("- anything past the nearest 10, unless you raise markers count",y,C.text)+18
      text("h2","SCRIPTREPO BOARD INSTALLED BEFORE v2.3.4?",X,y,C.accent)
      para("body","Click COPY JSON again and paste it over the old one. Your places are kept.",X,y+30,W,C.text)
    end },
  { s="Update Navigator", t="Update Navigator",
    draw=function()
      text("h2","FROM SCRIPTREPO",X,122,C.accent)
      local y=para("body","Updates arrive when you log in. If one just came out, log out and back in, then restart the board.",X,152,W,C.text)+18
      text("h2","FROM A FILE",X,y,C.accent)
      y=para("body","Download the newest ZIP and paste the new .txt over the old one.",X,y+30,W,C.text)+18
      text("h2","WHAT YOU KEEP",X,y,C.accent)
      y=para("body","Your places, routes and themes are on the databank, so they stay. The links stay too.",X,y+30,W,C.text)+18
      note("After pasting, check Edit LUA Parameters. Settings there, such as BaseChannel, go back to their defaults.",y,C.warn)
    end },
  { s="Chat commands", t="Handy chat commands",
    draw=function()
      local y=commands({{"nhelp","lists every command in Lua chat"},
        {"add NAME","saves where you are now"},{"sync","gets places from your base"},
        {"push","sends places to your base"},{"search NAME","finds a place in any list"},
        {"sort near","puts the closest places first"},{"markers on","shows your places in the world"},
        {"nav off","clears where you're going"}},112,200)+14
      note("See them all on the COMMANDS tab. Full instructions are in the ZIP and at:",y,C.text)
      text("code","github.com/ToobsTube/DU-Starmap-Navigator",X,y+24,C.warn)
    end },
  { s="GitHub page", t="Navigator on GitHub",
    draw=function()
      qrCode(X,116,407)
      local x,w=X+430,W-430
      text("h2","SCAN WITH YOUR PHONE",x,134,C.accent)
      local y=para("body","Point your phone's camera at the code to open the page.",x,166,w,C.text)+18
      text("h2","WHAT'S THERE",x,y,C.accent)
      y=para("small","The newest files, the full instructions, and what's new in each version.",x,y+30,w,C.text,22)+18
      text("h2","OR TYPE IT IN",x,y,C.accent)
      text("code","github.com/ToobsTube/",x,y+30,C.warn) text("code","DU-Starmap-Navigator",x,y+52,C.warn)
    end },
  not isScr and { s="Menu won't move", t="The menu won't move",
    draw=function()
      local y=intro("The menu follows four of DU's piloting controls. Press Esc, open the controls settings, and check the PILOTING section:")+8
      y=rows({{"ASCEND","Up arrow"},{"DESCEND","Down arrow"},{"STRAFE LEFT","Left arrow"},{"STRAFE RIGHT","Right arrow"}},y)+14
      y=note("Hold Alt while you press them, and sit in your seat.",y,C.text)+8
      note("Left and Right seem backwards? They swap when the menu opens to the left. The arrows in the menu show which way.",y)
    end } or nil,
} end

-- Every chat command. Each page: name in the list, title, width of the command boxes, rows.
local function CommandTab()
  local pages={
    {"Places","Places",330,isScr and {
      {"add NAME","saves where you are now"},{"add NAME ::pos{..}","saves those coordinates"},
      {"rename NEW NAME","renames the selected item"},{"setpos ::pos{..}","moves the selected place or stop"},
      {"del","deletes the selected item (type it twice)"},{"lock","locks it: no push, no change by sync"},
      {"unlock","unlocks it"},{"heading","shows which way you're facing"},
      {"heading 45","sets its parking heading (or: here, clear)"},{"list","prints your places in Lua chat"}}
    or {{"add NAME","saves where you are now"},{"add NAME ::pos{..}","saves those coordinates"},
      {"rename OLD > NEW","renames a place"},{"del NAME","deletes it (type it twice)"},
      {"lock NAME","locks it: no push, no change by sync"},{"unlock NAME","unlocks it"},
      {"coords NAME","prints its coordinates in Lua chat"},{"heading","shows which way you're facing"},
      {"heading NAME > 45","sets its parking heading (or: here, clear)"},{"list","prints your places in Lua chat"}}},
    {"Routes",isScr and "Routes (click the route first)" or "Routes",330,isScr and {
      {"newroute NAME","makes an empty route"},{"addstop PLACE","adds a saved place as the last stop"},
      {"addstop A; B; C","adds several, in that order"},{"addstop ::pos{..}","adds coordinates as a stop"},
      {"delstop 2","removes stop 2 (type it twice)"},{"del","deletes the selected item (type it twice)"},
      {"nav","starts the route at stop 1"},{"next","goes on to the next stop"},
      {"prev","goes back one stop"},{"routes","prints your routes in Lua chat"}}
    or {{"newroute NAME","makes an empty route"},{"addstop ROUTE > PLACE","adds a saved place as the last stop"},
      {"addstop ROUTE > A; B; C","adds several, in that order"},{"addstop ROUTE > here","adds the place you're flying to"},
      {"delstop ROUTE 2","removes stop 2 (type it twice)"},{"renameroute OLD > NEW","renames a route"},
      {"delroute NAME","deletes it (type it twice)"},{"next","goes on to the next stop"},
      {"prev","goes back one stop"},{"routes","prints your routes in Lua chat"}}},
    {"Find and fly","Find a place and fly to it",250,isScr and {
      {"search NAME","finds it in any list"},{"search","shows everything again"},
      {"sort near","puts the closest places first"},{"sort name","goes back to A-Z"},
      {"nav","goes to the selected place"},{"nav off","clears where you're going"},
      {"status","prints where you're going"},{"nhelp","prints every command in Lua chat"}}
    or {{"search NAME","finds it in any list"},{"search","shows everything again"},
      {"sort near","puts the closest places first"},{"sort name","goes back to A-Z"},
      {"nav NAME","goes to a place or starts a route"},{"nav off","clears where you're going"},
      {"autofly on","moves through a route's stops by itself"},{"autofly off","stops doing that"},
      {"status","prints where you're going"},{"nhelp","prints every command in Lua chat"}}},
    {"Sync and import","Sync and import",250,isScr and {
      {"sync","gets places from your base"},{"push","sends your places to your base"},
      {"firstsync CHANNEL","connects to an org for the first time"},{"orgsync","gets places for the open org tab"},
      {"orgpush","sends that tab's places to the org"},{"awpunlock NAME","AWP mode: frees another ship's pad"},
      {"importarch","copies Arch HUD places (see SHIP, step "..(isScr and 6 or 7)..")"},{"importsaga","copies Saga routes (see SHIP, step "..(isScr and 6 or 7)..")"}}
    or {{"sync","gets places from your base"},{"push","sends your places to your base"},
      {"firstsync CHANNEL","connects to an org for the first time"},{"org NAME","switches to that org"},
      {"orgsync","gets that org's places"},{"orgpush","sends your places for that org to it"},
      {"importarch","copies Arch HUD places (see SHIP, step "..(isScr and 6 or 7)..")"},{"importsaga","copies Saga routes (see SHIP, step "..(isScr and 6 or 7)..")"}}},
    {isScr and "Markers" or "Markers and menu",isScr and "World markers" or "World markers and the menu",250,{
      {"markers on","shows your places in the world"},{"markers off","hides them"},
      {"markers count 20","shows the nearest 20 (up to 50)"},{"markers rate 15","updates less often, if your game is slow"},
      {"markers test","prints a check in Lua chat"}}},
    {"Themes","Themes (ships, base and org Admin)",330,{
      {"theme","prints the colors you have now"},{"theme accent #00C8FF","changes one color"},
      {"theme save NAME","saves your colors under a name"},{"theme load NAME","uses a saved theme"},
      {"theme profiles","lists your saved themes"},{"theme export","prints a theme you can copy"},
      {"theme import T:..","loads a copied theme"},{"theme push","ships: sends your theme to your base"},
      {"theme reset","goes back to the normal colors"}}},
    {"At your base","At your base board",250,{
      {"tab NAME","opens an org's tab (pads: tab awp)"},{"add NAME ::pos{..}","adds a place on the open tab"},
      {"rename NEW NAME","renames the selected item"},{"setpos ::pos{..}","moves the selected place"},
      {"del","deletes the selected item"},{"listorgs","prints the orgs it has saved"},
      {"allow NAME","lets a player or ship sync"},{"deny NAME","takes them off the list"},
      {"allowlist","prints who can sync"}}},
    {"At an org base","At the org's Admin board",250,{
      {"add NAME ::pos{..}","adds a place"},{"rename NEW NAME","renames the selected item"},
      {"setpos ::pos{..}","moves the selected place"},{"del","deletes the selected item"},
      {"addmember NAME","their pushes skip PENDING"},{"removemember NAME","their pushes wait in PENDING again"},
      {"listmembers","prints the member list"},{"setorg NAME","changes the org's name"},
      {"setch CHANNEL","changes the org's channel"}}},
  }
  if not isScr then
    for _,c in ipairs({{"hudpos 13 15","moves the menu (% across, % down)"},
      {"hudside left","opens the menu to the left (or: right)"},{"hudside auto","goes by where the menu is"}}) do
      table.insert(pages[5][4],c)
    end
  end
  local out={}
  for i,pg in ipairs(pages) do
    out[i]={s=pg[1],t=pg[2],draw=function()
      local y=commands(pg[4],106,pg[3])+12
      if #pg[4]<9 then note("Words in CAPITALS are yours to fill in. You don't have to type in capitals.",y+6) end
    end}
  end
  return out
end

-- ── Frame ──
-- name, pages, x and width of its button
local Tabs={{"SHIP",ShipTab,286,92},{"USE IT",UseTab,386,106},{"BASE",BaseTab,500,96},
  {"ORG BASE",OrgTab,604,136},{"HELP",HelpTab,748,92},{"COMMANDS",CommandTab,848,150}}
local Steps=Tabs[Tab][2]()
if Page>#Steps then Page=#Steps end    -- BACK into the previous tab lands on its last step

setNextFillColor(Lb,C.bg[1],C.bg[2],C.bg[3],1) addBox(Lb,0,0,RW,RH)
box(0,0,1024,50,C.panel,nil,0)
text("h2","NAVIGATOR GUIDE",20,25,C.accent)
line(0,50,1024,50,C.line) line(266,50,266,549,C.line) line(0,549,1024,549,C.line)

local goT,goP
for i,t in ipairs(Tabs) do
  local x,w=t[3],t[4]
  local on,hov=i==Tab,hit(x,7,w,36)
  box(x,7,w,36,(on or hov) and C.sel or C.bg,on and C.accent or C.line)
  text("h2",t[1],x+w/2,25,on and C.text or C.dim,AlignH_Center)
  if hov and released then goT,goP=i,1 end
end
for i,st in ipairs(Steps) do
  local y=66+(i-1)*52
  local on,hov=i==Page,hit(10,y,246,44)
  if on or hov then box(10,y,246,44,on and C.sel or C.panel,on and C.accent or C.line) end
  text("h2",Tab==5 and "?" or tostring(i),28,y+22,C.accent)
  text("small",st.s,56,y+22,on and C.text or C.dim)
  if hov and released then goT,goP=Tab,i end
end
-- These pages differ per ship version: show which one, and let a click swap it.
if Tab==1 or Tab==2 or (Tab==3 and Page==6) or (Tab==4 and Page==6) or (Tab==6 and Page<6) then
  local hov=hit(10,482,246,54)
  box(10,482,246,54,hov and C.sel or C.panel,C.line)
  text("small","Showing: "..(isScr and "SCREEN" or "NO SCREEN"),24,498,C.text)
  text("small","click to switch version",24,520,C.dim)
  if hov and released then Ver=isScr and "noscreen" or "screen" end
end

local st=Steps[Page]
text("h1",st.t,X,80,C.text)
st.draw()
if st.done then
  box(X,482,W,54,C.goodbg,C.good)
  text("small",st.head or "YOU SHOULD NOW HAVE",X+14,498,C.good)
  text("small",st.done,X+14,520,C.text)
end

if button("BACK",20,559,150,44,Tab>1 or Page>1) then
  if Page>1 then goT,goP=Tab,Page-1 else goT,goP=Tab-1,99 end
end
text("small",Tabs[Tab][1]..(Tab==5 and "" or (Tab==6 and "  -  page " or "  -  step ")..Page.." of "..#Steps),512,581,C.dim,AlignH_Center)
local last=Page==#Steps
if button(last and Tab<5 and Tabs[Tab+1][1].." >" or "NEXT",854,559,150,44,not last or Tab<#Tabs) then
  if last then goT,goP=Tab+1,1 else goT,goP=Tab,Page+1 end
end
if goT then Tab,Page=goT,goP end

requestAnimationFrame(hit(0,0,1024,613) and 2 or 15)
