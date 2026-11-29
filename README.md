# Bonk Quest

A goofy 3D action game for playing with friends on the same Wi-Fi. Make a ridiculous bean, then team up against **Lord Quackington** (a 6-meter rubber duck) or fight each other plus bots in a shrinking-ring **Brawl**.

## Play it

1. Install **Godot 4.7.2, the standard version** (not .NET) from https://godotengine.org/download. Unzip it and run it. There's no installer.
2. In Godot's Project Manager, click **Import**, pick this folder's `project.godot`, then click **Import & Edit**.
3. The first open takes a minute while Godot builds its cache. Then press **F5** (or the ▶ button at the top right).

Everyone who plays needs the project folder and Godot, until you package builds (see the end).

## Playing together (same Wi-Fi)

1. One person clicks **Play Together → Host**. The lobby shows their IP, for example `192.168.1.23`.
2. Everyone else clicks **Play Together**, types that IP, and clicks **Join**.
3. The first time, Mac and Windows ask whether to allow network connections. Click **Allow**, or nobody can join.
4. The host picks **Boss Arena** or **Brawl** and clicks **Start!** Up to 8 players can join, and Brawl fills empty slots with bots.

If joining says "Couldn't reach host", check that both computers are on the same Wi-Fi network (not a guest network) and that the host clicked Allow on the firewall prompt.

## Controls

| | Keyboard & mouse | Controller |
|---|---|---|
| Move / look | WASD / mouse | Left stick / right stick |
| Jump (press again in the air to double jump) | Space | A |
| Sprint | Shift | LB or L3 |
| Dodge roll (air dash in the air) | Right mouse or Alt | B |
| Slide (while sprinting) | Ctrl or C | R3 |
| Light attack (press repeatedly for a 3-hit combo) | Left mouse | RB |
| Heavy attack | F | RT |
| Lock on | Q or middle mouse | LT |
| Spend level-up points | Tab | Back/Select |
| Menu | Esc | Start |

Stamina (green bar) drains when you sprint, dodge or attack. The dodge roll makes you briefly invincible, so roll *through* attacks. In the boss fight, jump over the slam shockwave.

## Modes

- **Boss Arena (co-op):** cross the bridge, beat the goblins, and step through the fog to wake the duck. Your XP and levels carry over between matches. If everyone dies, the fight resets.
- **Brawl:** free-for-all with friendly fire on. Stay inside the pink ring. Last bean standing wins.
- **Practice** (main menu): either mode by yourself, offline.

## Making double-clickable builds (later)

In Godot: **Project → Export**. The first time, click the link to download export templates. Then pick **Windows Desktop** or **macOS** and click **Export Project**. Builds go to `export/`. On a Mac, the first time you open an unsigned app you need to right-click it, then choose **Open**.

## For developers

- Tests: `tests/run.sh` (headless). Set `GODOT=/path/to/godot` if Godot isn't on your PATH.
- Screenshots: `godot --path . -s res://tools/shoot.gd -- --scene=res://modes/boss_arena.tscn --out=/tmp/x.png`
- Quick launch flags: `-- --practice=res://modes/brawl.tscn`, `-- --autohost=res://modes/boss_arena.tscn --players=2`, `-- --autojoin=127.0.0.1`
- Design: `docs/2026-11-25-first-slice-design.md`. Plan: `docs/superpowers/plans/2026-11-25-first-slice.md`.
- Everything visual is built in code from simple shapes and shaders (`fx/`), so there are no asset files to manage.
