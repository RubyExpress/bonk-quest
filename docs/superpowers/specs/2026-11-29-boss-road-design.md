# Boss mode: the road to the duck

Date: 2026-11-29. Status: draft for Jake's approval.

## Why

Boss mode is one bridge of goblins and then the duck. Jake wants the duck to feel earned: a run of steps that get harder one after another, alternating fights and obstacle courses, with save zones between them so progress sticks. It should also finally put the movement kit (double jump, air dash, slide, dodge) to work outside of fights.

Success means a first run to the duck takes about 5 to 8 minutes, each step is noticeably harder than the last, and dying sets you back to the last campfire rather than to the start.

## Goals

- Four steps between the start and the duck, alternating fight and obstacles, each harder than the one before.
- A save zone (campfire) before each step and right before the fog wall.
- Two new enemy types (archer goblin, shield goblin) and four hazard types (moving platform, swinging hammer, crumbling floor, an air-dash gap).
- Co-op on two computers works exactly as well as solo.

## Non-goals

- Changing the duck fight itself.
- New bosses, a hub, or multiple routes.
- A save that survives quitting the game. Campfires last for the current match only.
- Brawl changes.

## Anti-goals

- A step that's unfair or unreadable, such as a hammer that hits you when it visually missed, or arrows you can't see coming.
- Falling over and over on an obstacle stretch while your partner sits waiting with nothing to do.
- Obstacles that behave differently on the two computers (a platform in a different spot for each player).
- A run so long that losing at the duck makes you not want to try again. The last campfire is right at the fog wall.

## Approaches considered

- **A. One long connected level. Picked by Jake.** A single world from the start camp toward the duck's island, which stays visible in the distance. It builds on the existing Boss Arena, and co-op stays in one scene.
- B. Separate levels per step with loading between them. Each step is easier to build alone, but loading breaks the journey feel, both computers must switch scenes in sync, and the island is out of sight.

## Design

### The route

Players move from the start camp toward the island along one line, with the island at the far end. Water is everywhere below, so falling means dying, as it does today.

```
START CAMP 🔥 ─ 1. Goblin Bridge ─ 🔥 ─ 2. Hop Gardens ─ 🔥 ─ 3. Goblin Fort ─ 🔥 ─ 4. The Gauntlet ─ 🔥 ─ fog wall ─ 🦆
```

1. **Goblin Bridge (fight, easy):** today's bridge and its 4 regular goblins.
2. **Hop Gardens (obstacles, easy):** a chain of small floating islands over the water. Gaps grow from a plain jump to a double jump. One platform slides back and forth across a wide gap. A wrong jump means a swim (a fall).
3. **Goblin Fort (fight, hard):** a walled yard with a gate in and a gate out. About 6 regular goblins, 2 archer goblins on raised walkways, and 2 shield goblins at the exit gate. The exit gate stays shut until every goblin in the fort is down.
4. **The Gauntlet (obstacles, hard):** a narrow walkway with swinging hammers that knock you off if they connect, then a stretch of floor tiles that crumble a moment after you step on them, then a final gap too wide for a double jump that needs an air dash.

The last campfire sits right before the fog wall. The duck fight starts exactly as it does today.

### Save zones (Bean Bonfire)

- A small stone ring with a cartoon flame. It's unlit until any player touches it. Lighting it plays a banner ("BONFIRE LIT") and a sound.
- Lighting one heals every living player to full and sets it as the team's respawn point. A later campfire replaces an earlier one; there's no going backward.
- Steps behind the newest lit campfire stay cleared.

### Dying and resetting

- **One player dies:** they respawn at the team's newest lit campfire after 4 seconds. Their partner keeps playing.
- **Everyone down at once** (nobody standing before the first 4 s respawn comes back): the step right after the newest lit campfire resets. Its enemies return, its crumbled floor rebuilds, and if the duck was awake he resets to full health and sleeps. Everyone respawns at the newest lit campfire.
- **Falling into the water** counts as dying, as today.
- XP from goblin kills stays earned across deaths.

### New enemies

- **Archer goblin:** keeps its distance (prefers about 10 to 14 m), stops, draws for about 0.8 s with a visible wind-up, then fires a slow, bright arrow that flies straight. The arrow can be dodged, rolled through, or outrun. Low health.
- **Shield goblin:** holds a big wooden shield in front. Light hits from the front are blocked (a "clunk" and no damage). A heavy hit from the front breaks its guard for a couple of seconds. Hits from the side or behind always land. It walks slower and pokes like a regular goblin.
- Both give more XP than a regular goblin.

### Hazards

- **Moving platform:** slides between two points on a fixed rhythm. Players standing on it ride along.
- **Swinging hammer:** a big pendulum across the walkway. Getting hit does a little damage and a big sideways knockback, which off the walkway means falling.
- **Crumbling floor:** tiles shake when stepped on and drop about 0.7 s later, then come back about 4 s later. They also come back when the step resets.
- **Air-dash gap:** just a gap sized so a double jump falls short and a double jump plus air dash makes it. A sign before it says "AIR DASH!" with the control.

Everything that moves runs off the shared match clock, so a platform or hammer is in the same place on both computers.

### Difficulty ramp

- Step 1 is today's bridge as is.
- Step 2 has short gaps and one slow moving platform.
- Step 3 brings both new enemy types at once, with numbers above.
- Step 4 combines three hazard types with no breather between them, and the air dash at the very end.

## Constraints

- Godot 4.7, GDScript, everything built in code from primitives (no imported assets).
- Online is host-authoritative for enemies, damage, campfires and resets. Each player still moves their own bean locally.
- Hazard hits on players go through the host like other hits, so both computers agree on who got bonked.
- The existing headless test suite keeps passing; new rules get tests.

## Calls left to the builder

- Exact layout and measurements of each step, as long as they meet the descriptions and the difficulty ramp above.
- How arrows are built (a simple host-run projectile is fine).
- Exact enemy health, damage, XP and timings, tuned by playtesting.
- Visuals and sounds, in the game's existing style.

## Builder's calls (made while writing this; Jake can override)

- 4 s solo respawn delay.
- The fort's exit gate locks until the fort is cleared, so you can't skip the hardest fight.
- Lighting a campfire heals everyone alive, not just whoever lit it.
- Campfires only move forward.
- The duck stays as is.
- A wipe is "nobody standing", checked the same way as today; the step that resets is the one right after the newest lit campfire.
