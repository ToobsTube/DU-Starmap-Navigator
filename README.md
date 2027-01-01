# DU Starmap Navigator v2.4.0

A waypoint and route navigation system for **Dual Universe** built on Programming Boards. Save locations, build multi-stop routes, share waypoints with your org, and calculate realistic travel times — all from a screen UI or an AR HUD.

---

## What's new in v2.4.0

- **AWP mode (screen version)** — for a small work ship that hops around your base. Turn it on in SETTINGS and the screen becomes big buttons, one for each pad you save. Tap a pad to set it as your destination, and tap its padlock to lock it to that ship.
- **Pads sync on their own** — one SYNC button shares pads between your AWP ships through your personal base or an org base. Regular ships never get them, and the base and Org Admin boards have a new **AWP PADS** tab. Pad changes from org members go straight in, and everyone else's wait in PENDING.
- **The menu opens toward the middle (no screen)** — when the heads-up menu is on the right half of your screen, its panels now open to the left, and the Alt + Left / Right keys and arrows swap to match. Choose a side yourself with SETTINGS → Menu Opens or `hudside left`, `right`, or `auto`.
- **Fixes on the base boards** — `setpos` on a personal base's org tab changed the Personal waypoint instead. Long PENDING lists on the Org Admin board could go blank.

Upgrading from v2.3.6: re-import your ship PBs. To share pads, re-import your base PBs too, and do **both org base PBs together**. Older ships still sync with the new bases as before. Links and saved waypoints, routes, and themes are kept. On ScriptRepo, click **COPY JSON** and paste it again on the Screen ship, personal base, and org Sync boards, or pads won't sync.

## What's new in v2.3.6

Finding places is easier on **both ship versions**.

- **Search everything** — `search NAME` looks through your waypoints, routes (including their stops), org places, and the atlas, and opens a list that has a match. `search` on its own shows everything again. The screen version also has a **SEARCH** button in SETTINGS.
- **Nearest first** — `sort near` puts the closest places at the top of every list, and `sort name` goes back to A-Z. There's a button for it in SETTINGS on both versions, and your choice is remembered.
- **Easier rename (no screen)** — `rename OLD NAME NEW NAME` and `renameroute` now work without the `>` when the old name matches a saved one. If it can't tell, the message shows where the `>` goes.

Upgrading from v2.3.5: re-import your ship PBs. The base PBs only changed their version number. Links and saved waypoints, routes, and themes are kept.

## What's new in v2.3.5

Fixes for **org bases**, plus easier member management.

- **Org syncs go to the org's tab** — since v2.2, both ship versions put everything from an org sync under Personal. Updating the org's Sync PB fixes this for its members too, even on ships that haven't updated.
- **Pushes from listed members arrive** — an `orgpush` from someone added with `addmember` was accepted but never saved. It now waits on the shared databank, and the Admin PB adds it within a few seconds, or the next time it's turned on.
- **PENDING only shows what's new or different** — pushed places and routes that match what the org already has are skipped. If a player pushes a changed place again before you review it, only their newest version waits.
- **Add members by name** — `addmember NAME` and `removemember NAME`, in any capitals. ID numbers still work. See [Org Members and Pushes](INSTRUCTIONS.md#org-members-and-pushes).

Upgrading from v2.3.4: re-import **both org base PBs together**, then your ship PBs. The personal base PB only changed its version number. Links and saved data are kept. Org places that already landed in Personal have to be deleted by hand; if you've used `push` since, delete them on your personal base too, or `sync` brings them back.

## What's new in v2.3.4

- **World markers** — see your saved places floating in the world as you look around, on both ship versions. Round dots are waypoints, orange diamonds are route starts, and the name and distance appear when you look toward one. They're for viewing only and never change your destination. Off by default: type `markers on`, or use SETTINGS → World Markers. `markers count N` sets how many show (nearest first).
- **Clearing nav also clears Helmsman** — CLEAR NAV or `nav off` now tells Helmsman to drop its target and stop its autopilot, when it shares your flight-script databank and its version supports it. Restarting the PB or arriving doesn't send this. Arch HUD and Saga aren't affected.
- **Atlas from ScriptRepo** — on servers with the ScriptRepo mod, `CustomAtlas` can be a public collection, written as `owner/collection`.

Upgrading from v2.3.3: re-import your ship PBs. The base PBs only changed their version number. Links and saved waypoints, routes, and themes are kept.

## What's new in v2.3.3

- **Restarting the PB no longer resets your destination** — on both ship versions, the last target is remembered but not put back on the map or sent to your flight script. It shows as **(saved)** until you pick it again, so a destination you set on the map (or in your flight script) survives a restart. Picking a saved route again resumes at the stop you were on, and Auto Fly ignores a saved target until you pick it.
- **Arrived targets clear themselves** — if the ship is within 200 m of the saved target when the PB starts, it's cleared (`[NAV] Already at NAME - nav cleared`) instead of marking the spot you're parked at.

Upgrading from v2.3.2: re-import your ship PBs. The base PBs only changed their version number. Links and saved waypoints, routes, and themes are kept.

## What's new in v2.3.2

- **Parking headings** — when you mark a waypoint where you are near a planet, Navigator saves which way the ship is facing and sends it with the destination (`NAME|::pos{...}|hdg=32.0`), so a flight script that supports it can park facing that way. Set or change it with `heading` in chat; it shows in the list as `↑ 32°` and travels with push/sync. Untick `ParkHeading` to turn it off. Arch HUD and Saga ignore it.
- **Delete needs a confirm** — on the screen version, DEL WP / DEL ROUTE / DEL STOP change to **CONFIRM**; click again within 5 seconds. In chat, `del`, `delstop`, and `delroute` must be typed twice. Locked waypoints must be unlocked first.
- **LOCK / UNLOCK button** on the screen version, and `lock` / `unlock` on their own act on the selected waypoint.
- **HELP panel (screen version)** — Settings → HELP shows the buttons and most-used chat commands on the screen, for boards started by a switch, where console output doesn't show.
- **Time Calc (no screen)** — the selected row now highlights, and Alt → navigates to it. The list now includes org waypoints and personal/org routes, with one total time for the whole route.
- **`add NAME` on an existing waypoint** (no screen) moves it to your position, or to the coords you give.

Upgrading from v2.3.1: re-import the PBs you use, **including your base PBs** so parking headings are kept when syncing. Saved waypoints, routes, and themes are kept.

## What's new in v2.3.1

- **Sync fix: receiver works in any slot** — since v2.2 a PB only heard sync replies if its Receiver happened to be in one particular slot, so `sync` could say it was requested and then never load anything. Every PB now listens on all slots.
- **Rename on the no-screen PB** — `rename OLD NAME > NEW NAME` for waypoints and `renameroute OLD NAME > NEW NAME` for routes. Coords, locks, and stops are kept. Renaming to change only the capitalization (e.g. `home` → `Home`) now works on every PB.
- **"Navigator" widget** — both ship PBs show a widget titled Navigator so it's clear what's running. Untick the `NavWidget` parameter to keep the board's default widget (it shows your own PB name).
- **`nhelp` everywhere** — every PB's startup line and messages now point to `nhelp`, and the base PBs accept it too (plain `help` still works on bases).
- **Flight-script databank detection** — the optional 2nd databank is recognized from more flight scripts' data, not just Arch HUD and Saga. You can also rename it to include "flight" so it's picked up right away. The startup line now reads `[NAV] Flight-script bank=OK`.
- **Clearer linking instructions** — link elements in any order; leaving out optional ones is fine. When adding a flight-script databank, link Navigator's own databank first.

Upgrading from v2.3: re-import the PBs you use. Nothing else changes, and all saved data is kept.

## What's new in v2.3

- **Settings panel (screen version)** — SYNC / PUSH / FIRST ORG SYNC / THEME moved off the main screen to a SETTINGS panel (footer button). The navigation panel uses a compact two-column button layout that no longer overlaps the target info.
- **Click to add route stops** — click ADD STOP, then click waypoints in the order you want them. Chat also takes several stops at once: `addstop Home; Mine; ::pos{...}` (screen) or `addstop ROUTE > Home; Mine` (no screen).
- **`nhelp` instead of `help`** on ship PBs, so Navigator doesn't answer your flight script's `help`. Common flight-script commands no longer produce "Unknown command" messages.
- **Map destination is yours again** — Navigator sets the DU map destination when you navigate and then leaves it alone, instead of re-setting it every second.
- **Scrollbars** with step arrows and drag-to-scroll on every list; the ATLAS tab shows two columns of bodies.
- **Fixes** — clicking the same button twice in a row (ADD STOP, NEXT STOP, MARK WP…) now works every time; no more "Invalid destination:" when nav is cleared or the PB stops; correct version shown on screen; plus a `nav_ap_dest` databank key for flight scripts that read it.

Upgrading from v2.2: re-import the PBs you use. Saved waypoints, routes, and themes are kept, and v2.3 ships still sync with v2.2 bases.

---

## Features

- **Waypoints & Routes** — Save any position as a waypoint. Group them into multi-stop routes and step through them one at a time.
- **Screen UI** — Clickable three-panel interface: waypoint list, route list, and navigation panel with distance and travel time. Sync, push, and theme live on a separate settings panel to keep the main screen clean. Build routes by clicking waypoints; scroll long lists with arrows or by dragging.
- **Search & Sort** — Find a place by name across your waypoints, routes, orgs, and the atlas, and list the nearest places first, on both ship versions.
- **AR HUD (No Screen)** — Full keyboard-driven overlay that works without a screen unit. Shows navigation, waypoints, routes, and a travel time calculator.
- **World Markers** — Optional view-only markers floating over your saved waypoints and route starts, on both ship versions.
- **AWP Mode** — Big pad buttons for a small work ship, with pads locked to a ship and synced apart from your waypoints (screen version).
- **Personal Base Sync** — Push and pull waypoints between your ship and your base over emitter/receiver.
- **Org Sharing** — Org bases serve waypoints to any ship that syncs. Ships add org connections once with `firstsync` and refresh any time after that.
- **Multi-Org Support** — One ship can be connected to any number of org bases, each with its own tab.
- **Travel Time Calculator** — Uses real burn physics (asymmetric accel/brake profile). Set thrust and brake force in kN from your ship stats — mass is read automatically so estimates stay accurate as cargo changes. Cruise speed is auto-detected from your ship's actual max speed by default; set it manually to plan a slower trip on purpose (e.g. to save fuel).
- **Theme Editor** — Built-in color picker on every PB. Eight color slots control the full UI palette. Themes are saved to the databank and survive restarts. A ship can also `theme push` its theme straight to its base's databank, and any ship that later `sync`s pulls it back down as a loadable profile — no copy/pasting an export string through Lua chat required.
- **Atlas** — All planets, moons, and space stations built in. Navigate to any body directly from the UI.
- **Arch HUD Integration** — Sends waypoints directly to Arch HUD as temporary nav targets via a shared databank. No extra hardware needed.
- **Saga HUD Integration** — Sends waypoints directly to Saga HUD 4.22 as temporary nav targets via the same shared databank. Use `Saga_AP_4.22_Nav.json` from the Saga HUD folder.
- **Auto Fly** — Toggle that auto-advances route stops and auto-engages the connected HUD's autopilot. Screen version has an AUTO FLY button; no-screen version uses `autofly on/off`.
- **Waypoint Lock** — Per-waypoint lock flag (`lock`/`unlock` commands) that prevents locked waypoints from being pushed to base or overwritten by org syncs. Useful for ship-specific landing coords.
- **Slot Auto-Detect** — Link Screen/Databank/Receiver/Emitter to any of a PB's slots, in any order. Every PB probes what's actually linked at startup and tells you what it found — no fixed slot-number tables to follow.

---

## Files

| File | Purpose |
|------|---------|
| Navigator_Ship_Screen_v2.4.0.txt | Ship PB — clickable screen UI |
| Navigator_Ship_NoScreen_v2.4.0.txt | Ship PB — AR HUD, no screen required |
| Navigator_Base_v2.4.0.txt | Personal base PB |
| Navigator_OrgBase_Admin_v2.4.0.txt | Org base — admin and editing |
| Navigator_OrgBase_Sync_v2.4.0.txt | Org base — serves waypoints to ships |

All files are in the `dist/` folder. Tools (backup/restore, databank inspector) are in `dist/tools/`.

### Setup guide for an in-game screen

A clickable, step-by-step guide to installing and using Navigator, shown on a screen in the game. It covers ships, personal bases, org bases, common problems, and the chat commands. It's optional and separate from the Navigator boards. Pick one:

- [Navigator_Guide_Screen.lua](dist/guide/Navigator_Guide_Screen.lua) — needs only a screen. Copy all of it, edit the screen's content, choose Lua, and paste.
- [Navigator_Guide.txt](dist/guide/Navigator_Guide.txt) — for a programming board linked to one or more screens. Copy all of it, right-click the board, and choose Advanced → Paste Lua configuration from clipboard. Then turn the board on.

---

## Quick Start

**Playing on The Consortium (CG)?** You can get every board in-game from ScriptRepo instead of downloading it: open the **PUBLIC** tab, pick a `toobstube/navigator_...` collection, click **COPY JSON** and paste it onto your programming board. Most updates then arrive by themselves. See *Get It from ScriptRepo* in [INSTRUCTIONS.md](INSTRUCTIONS.md).

### Personal use (ship + base)

1. Import `Navigator_Base_v2.4.0.txt` into a PB at your base. Slots are **auto-detected** — link a Screen Unit, Databank, Receiver, and Emitter to any of the PB's slots, in any order.

2. Import your chosen ship PB. Slots are **auto-detected** here too — link the required elements to any of the PB's slots, in any order:

   **Screen version:** Screen Unit, Databank, Receiver, Emitter — plus an optional 2nd Databank shared with your flight script (Arch HUD, Saga, etc.).

   **No-screen version:** Databank, Receiver, Emitter — plus an optional Screen Unit (for the mouse-driven Theme Editor) and an optional 2nd Databank shared with your flight script (Arch HUD, Saga, etc.).

   After activating either PB, check the Lua console: it prints a line like `[NAV] slot1=databank  slot2=receiver  slot3=emitter` (base prints `[BASE] ...`) confirming what it detected in each slot. If something looks wrong (e.g. an element shows up as `unrecognized`), that element isn't one of the supported types for this PB — check what's actually linked there.

3. Both PBs default to channel `NavBase` — no parameter changes needed unless you have multiple bases.
4. Activate both PBs. Type `sync` in Lua chat on the ship to pull waypoints from the base.

### Connecting to an org base

1. Make sure the org Sync PB is running. The channel name is shown on its screen.
2. Type `firstsync CHANNEL` in Lua chat (e.g. `firstsync NavOrg`).
3. The ship syncs and creates a new tab for that org automatically. Repeat for additional orgs.

---

## Documentation

- **[In-game setup guide](#setup-guide-for-an-in-game-screen)** — The setup steps on a screen in the game.
- **[INSTRUCTIONS.md](INSTRUCTIONS.md)** — Full setup guide: hardware, slot connections, export parameters, all chat commands, and troubleshooting.
- **[THEME_GUIDE.md](THEME_GUIDE.md)** — How to use the Theme Editor, chat commands, and sharing themes between PBs.

---

## Requirements

- Dual Universe (live server)
- Programming Board x 1-2 per construct
- Databank, Screen Unit, Receiver, Emitter as needed (see INSTRUCTIONS.md)

---

## License

Personal and org use in Dual Universe is welcome. Do not redistribute modified versions as your own work.
