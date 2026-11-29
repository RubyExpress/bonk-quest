class_name BrawlRules
extends RefCounted
## Round outcome and bot naming for Brawl.

const SILLY := [
	"Gary", "Noodle", "Chungus", "Biscuit", "Sir Wobbles", "Pickles", "Toast", "Meatball",
	"Gorp", "Bean Diesel", "Pudding", "Kevin", "Doug", "Waffles", "Nugget", "Crouton",
	"Spud", "Lil Bonk", "Gravy", "Mr. Jiggles",
]


## living: names of fighters still alive this tick.
static func result(living: Array) -> Dictionary:
	if living.size() == 1:
		return {"done": true, "winner": String(living[0]), "draw": false}
	if living.is_empty():
		return {"done": true, "winner": "", "draw": true}
	return {"done": false, "winner": "", "draw": false}


static func banner(r: Dictionary) -> String:
	if r.draw:
		return "DRAW. Everyone lost."
	return "WINNER WINNER BEAN DINNER: %s" % r.winner


static func bot_names(n: int, rng: RandomNumberGenerator) -> Array[String]:
	var pool := SILLY.duplicate()
	var out: Array[String] = []
	for i in n:
		if pool.is_empty():
			out.append("Bot #%d" % (i + 1))
			continue
		var k := rng.randi() % pool.size()
		out.append("Bot " + pool[k])
		pool.remove_at(k)
	return out
