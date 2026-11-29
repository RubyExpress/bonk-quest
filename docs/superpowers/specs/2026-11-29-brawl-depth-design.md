# Brawl depth: bigger map, pickups, weapon stats, extra lives

Date: 2026-11-29. Status: draft for Jake's approval.

## Why

Brawl is fun but shallow. Every round is the same: same flat arena, everyone hits identically, and nothing on the map is worth going for. Jake wants rounds with decisions in them: go for the heal or keep fighting, grab the Mega Mallet before the bot does, hold an extra life for the final two. Success means Brawl rounds play out differently each time and the endgame has swings.

## Goals

- A bigger arena with real verticality, so fights happen above and below you.
- 12 fighters (players plus bots) instead of 8.
- Pickups on the map: heals, power-ups, weapons, and extra lives.
- Weapons that play differently.
- Extra lives that bring you back mid-match, exactly as Jake described: in a final two where you hold a life and the bot doesn't, the bot KOing you respawns you somewhere inside the storm and the fight goes on. KOing him wins.
- Everything works in online Brawl with friends, not just in Practice.

## Non-goals

- Boss Arena changes. It's great as is. Weapon stats will apply there too (see below), but the boss fight isn't being redesigned.
- New art pipeline. Everything stays built from code and primitives, like the rest of the game.
- Matchmaking, Steam, internet play.
- Keeping the old small arena. Jake picked "upgrade Brawl in place."

## Anti-goals (would make this a failure even if it works)

- Pickups that bots ignore, so you always win the loot race and the final two is never in doubt.
- A map so big that rounds become 3 minutes of running around looking for someone.
- An extra life that makes the end of a round drag on forever.
- Frame rate tanking with 12 fighters on a normal PC.

## Approaches considered

- **A. Upgrade Brawl in place. Picked by Jake.** One mode, least to maintain, and the big map is the better version of the same idea.
- B. A separate "Mega Brawl" next to the current Brawl. Keeps quick rounds, but means two modes to balance and a menu change.
- C. One Brawl that picks randomly between the old and new arenas. Most variety, but double the map and tuning work, and the small arena gets cramped with 12.

## Design

### Map

- Arena radius about 90 m (up from 60). The storm starts at 90 and its stages are re-timed so a round still lasts about the same: roughly 2.5 to 3 minutes. Spawn ring moves out to about 60 to 75 m.
- Landmarks, all built from boxes, ramps and stairs like the current level:
  - **Central keep:** a two-story building with an open ground floor, stairs to a second floor, and a rooftop balcony. The Mega Mallet spawns on the roof.
  - **Three watchtowers** around the mid ring: a tall box with a ramp up and a small platform on top. Each has a pickup on top.
  - **Rooftop bridges** linking a few tall crates, so you can cross part of the map above the ground fight.
  - Scattered cover crates and ramps, as now, with fewer in the middle so the keep reads clearly.
- Layout is fixed (seeded), not random each match. That keeps it learnable and keeps every peer's map identical online.

### Fighters

- 12 total. Humans take slots first, bots fill the rest (online max stays 8 humans).
- Spawns: the shuffled, crate-checked spawn slots from today's fix, spread over 12 slots.

### Weapons

Each weapon changes the shared moveset rather than replacing it. Every weapon still does the 3-hit light combo plus a heavy.

| Weapon | Damage | Speed | Reach | Knockback | Feel |
|---|---|---|---|---|---|
| Baguette | 1.0x | 1.0x | 1.0x | 1.0x | Balanced |
| Rubber Fish | 0.75x | 1.35x faster | 0.9x | 0.8x | Fast and weak |
| Giant Spoon | 1.3x | 0.75x slower | 1.0x | 1.6x | Slow and heavy, launches people |
| Pool Noodle | 0.9x | 1.0x | 1.45x | 0.9x | Long reach |
| **Mega Mallet** (pickup only) | 1.6x | 0.95x | 1.2x | 1.8x | Simply better, rare |

- You start a Brawl holding the weapon you picked in the customizer.
- Walking over a weapon pickup swaps it in. Your old weapon drops where you stood, so someone else can take it.
- Weapon stats also apply in Boss Arena, since they're balanced as trade-offs. The Mega Mallet only exists in Brawl.
- The numbers above are a starting point and will be tuned by playtesting.

### Pickups

Floating, spinning, glowing icons you walk through to collect. The host decides who got it, so there are no double grabs online.

| Pickup | Effect | Where |
|---|---|---|
| Heal | +50 HP, up to max | Common, about 10 spots |
| Speed | +40% move speed for 10 s | About 4 spots |
| Big Bonk | 1.5x damage and knockback for 10 s | About 4 spots |
| Weapon | One of the 4 regular weapons | About 6 spots |
| Extra Life | Hold one; used automatically when you're KO'd | 3 spots, mostly in exposed or high places |
| Mega Mallet | The rare weapon | 1 spot, keep roof, appears once 30 s into the round |

- Pickups respawn about 25 s after being taken. Extra lives take about 45 s.
- Pickup spots outside the storm stop respawning, so loot concentrates in the middle as the ring closes.
- Holding one power-up while grabbing another of the same kind refreshes its timer. Speed and Big Bonk can be active together.
- You can't grab an Extra Life while already holding one. It stays on the ground for someone else.

### Extra lives and how a round ends

- When a fighter holding a life is KO'd: KO stars, a short "EXTRA LIFE!" moment, then about 2 s later they reappear at a random open spot inside the current storm, with full health and their weapon, and with about 2 s of invulnerability (shown by blinking).
- Last bean standing still wins. A fighter waiting to respawn counts as still in the match, so the round can't end while someone is about to come back.
- Falling off the world or dying to the storm also uses the life.
- If the storm has fully closed, there's no room left to respawn, so the life is lost and the KO is final. This guarantees rounds end.

### Bots

- Same fighting brain as today, plus a simple want-list: heal when hurt, grab an extra life or the Mega Mallet when one is close, otherwise grab a power-up or weapon if it's close and safe, otherwise fight.
- Bots never leave the storm to chase a pickup.
- Bots can climb stairs and ramps to reach things on towers and the keep. If a bot gets stuck trying to reach a pickup, it gives up on that one.

### HUD

- Bottom left: current weapon name and icon.
- Under the health bar: active power-ups with countdown bars.
- 💖 next to your name when you hold an extra life.
- Toasts: "Picked up Giant Spoon", "EXTRA LIFE USED!", "Bot Gravy grabbed the Mega Mallet!"
- Name tags over other fighters show 💖 when they hold a life, so you know who's coming back.

## Constraints

- Godot 4.7, GDScript, everything generated in code. No imported assets.
- Online play is host-authoritative. Pickups, weapon swaps, extra-life use and respawns are decided on the host and sent to everyone. Clients only ask.
- Weapon damage and knockback must go through the existing host hit checks. Longer reach has to be allowed for in the host's max-hit-distance check, or noodle hits will be rejected.
- The existing headless test suite must keep passing, and new rules get tests.

## Calls left to the builder

- Exact geometry and placement of the keep, towers and bridges, as long as the landmarks above exist and the bots can climb them.
- How weapon stats plug into the attack system (for example, per-weapon variants of the existing attacks).
- Exact storm stage timings for the new radius, aiming at a 2.5 to 3 minute round.
- Pickup visuals, sounds and particle effects, in the game's existing style.
- How bots path to raised pickups (simple steering plus give-up timers is fine; no full navmesh required).

## Builder's calls (made while writing this; Jake can override)

- One life max per fighter.
- Respawn invulnerability of about 2 s.
- The storm fully closed means no more respawns.
- An old weapon is dropped when you swap.
- Weapon stats apply in Boss Arena too.
