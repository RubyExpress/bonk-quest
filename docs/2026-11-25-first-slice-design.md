# Bonk Quest (working title): first playable slice

## Intent
Jake and his girlfriend want a goofy, meme-y 3D action game they can play together on two computers. It should feel good to move and fight in, look sharp in a stylized way, and lean into silly character customization. The long-term vision is an Elden Ring-style explore/boss/level-up mode plus a battle royale mode, possibly shipped on Steam later. This slice is the foundation for both modes, and it should already be fun on its own.

## Goals for this slice
- Two players on two computers (same Wi-Fi): one hosts, the other joins.
- Movement that feels tight and responsive: run, sprint, jump, double jump, dodge roll (with brief invulnerability), slide, and an air dash.
- Souls-lite combat: light and heavy attacks, stamina, health, lock-on, knockback, hit-stop and screen shake for impact.
- A funny character customizer: body color, proportions (head and body size), hats, faces or eyes, a silly weapon, and a name tag. The customization shows up for the other player too.
- Two playable modes:
  1. **Boss Arena (co-op PvE):** both players against one boss with several distinct attack patterns, plus a few minion NPCs. Kills give XP, XP gives levels, and levels give stat points.
  2. **Brawl (PvP):** both players plus bots, last one standing, with a shrinking ring. This seeds the future battle royale.
- Stylized look: toon shading, outlines, a bright palette, punchy particles, a nice sky.

## Non-goals (later, not now)
- Open world, multiple bosses, and a real battle royale map at scale.
- Playing over the internet (outside the same Wi-Fi), matchmaking, and Steam integration.
- Final art, music, and voice. Placeholder sound effects only.

## Anti-goals (a failure even if it "works")
- Floaty or laggy movement, especially for the player who joins rather than hosts.
- A realistic or gritty look that fights the meme tone.
- Content that is unreadable in combat (you can't tell what hit you).

## Constraints
- Must carry over to a Steam release later, so nothing gets thrown away.
- No art team: all visuals are built from code and simple shapes plus shaders, with no paid assets.
- Two trusted players, so anti-cheat doesn't matter.

## Approaches considered
- **Godot 4 (chosen):** free, a light install, exports to Steam, and has built-in multiplayer. The whole project is text files Claude can write and check. Jake handed this choice to Claude.
- **Browser game:** the fastest to share and test, but it would need a rebuild for Steam, has a lower graphics ceiling, and needs a hosted server to play together.
- **Unreal:** the highest graphics ceiling, but heavy and slow to iterate on, with far more engine than this needs.

## Claude's calls (correct any of these)
- Engine: latest stable Godot 4, GDScript, Forward+ renderer with a Compatibility fallback.
- Networking: Godot's built-in ENet. Each player moves their own character locally, so movement never lags for either player. The host decides hits, damage, NPCs and the boss.
- Characters: chunky "bean" bodies built from simple shapes, so customization is just swapping parts and colors.
- Weapons: silly melee weapons, such as a baguette, a rubber fish, or a giant spoon. They look different but share one moveset for now.
- Testing: Claude runs the project in its own workspace to catch errors and take screenshots. Jake and his girlfriend judge the feel.

## Left to the builder
Exact tuning numbers, the boss design specifics, the arena layouts, and the bot AI details.
