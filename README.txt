Levelmate 1.1.0 – Leveling assistant for WoW Forever
====================================================

Levelmate plans the most efficient quest route from level 1 to 60: which
quest to accept, complete or turn in next, where to fly, when your
hearthstone is worth it and when to visit your class trainer.

Requirements
- QuestieDB (provides quest and NPC data).
- Optional: TomTom (extra waypoints), What's Training (spell prices with
  reputation discounts).

Installation
1. Close WoW.
2. Copy the "Levelmate" folder to World of Warcraft\_forever_\Interface\AddOns
   (or install it with the CurseForge app).
3. Start WoW. On first login you choose a mode.

The window
- Top: level, time to next level, unspent talent points. On the right:
  scroll (new spells at your trainer), arrow on/off, mode, settings.
- Below: recommended zones for your level.
- The card shows the current step with a rating, XP and time.
  "Later" postpones the step (it returns after half a level), "Skip" removes
  a quest from the route for good. The arrow brings the last step back right
  away, /lm skipped clear brings all back.
- Click a quest name: quests in your log open the quest log, quests you still
  have to accept open the world map at the quest giver.
- "Next steps" and "Quest log" can be folded open/closed with a click.
- The minus button next to the title collapses the window to the current step,
  the lock protects all Levelmate windows against moving and resizing.
- Dungeon window (key icon): dungeons for your level with their quests
  ("First" puts a quest at the top of your route, "Map" shows where it starts),
  bosses and the loot you got from them. With AtlasLoot installed, the Loot tab
  shows every boss's full loot table with drop chances.
- Class trainer: becomes a step when you can learn new spells and the
  trainer is nearby or you are in their capital city.

Helpers (Settings → Comfort)
- Best quest reward: a golden frame marks the best reward for your class
  (uses GearQuest Forever if installed).
- Quest enemies get icons with your progress on their nameplates: sword = kill,
  backpack = drops a quest item (e.g. 3/8, up to two objectives side by side).
- Quest items in your bags: check = needed, ! = starts a quest, ? = quest
  still open, X = can go (Blizzard bags, Baganator and Bagnon).
- Inn tip when you log out outside an inn.
- Optional (off by default): accept route quests and turn in finished quests
  automatically, sell grey items, repair. Hold Shift to skip once.

Language
- Settings (gear icon) → "Language": Automatic (game language), Deutsch or
  English. Quest, NPC and zone names always follow your game language.

Minimap button
- Left-click: window, right-click: mode, Shift+left-click: arrow.

Commands
/lm            show window
/lm hide       hide window
/lm options    settings
/lm mode       choose mode
/lm arrow      arrow on/off
/lm tomtom     TomTom waypoints on/off
/lm minimap    minimap button on/off
/lm scale 0.8  window size (0.5 to 1.5)
/lm reset      reset skipped quests and window position
/lm why <quest>  explains why a quest is (not) suggested
/lm map        route on the world map on/off
/lm paths      known zone crossings and paths
/lm skipped    quests skipped for good (/lm skipped clear: bring all back)
Right-click the arrow: straight to the target / follow the path again
/lm trainer    shows what Levelmate knows about trainers and spells
/lm export     learned paths as text to copy (e.g. to send to the developer)
/lm import     add paths from such a text
/lm smart      measured XP per minute
/lm group      group mode: which group members (with Levelmate) share your quests
/lm group window  small window with your group members, level and shared quests
/lm session    time, quests and XP of this and your last session
/lm bags       quest items you no longer need
/lm tips       show the introduction again
/lm perf       addon processing time
/lm first <quest>  put a quest from your log first (/lm first: normal order)
/lm ascent     record a way up (ramp/lift/bridge): start at the bottom, again at the top
/lm bug        bug report to copy (for Discord)
/lm diag       diagnostics

Notes
- Times and XP are estimates; Levelmate learns your pace while you play.
- Levelmate ships with starter knowledge (known zone crossings and paths)
  and keeps learning while you play. Learned paths are stored on your PC
  only and shared with other Levelmate users in your group.
- Unofficial fan-made addon, not affiliated with Blizzard Entertainment.
