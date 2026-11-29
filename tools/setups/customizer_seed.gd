extends RefCounted
## Screenshot setup: show a seeded random look in the customizer (SEED env var).
static func setup(root: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(OS.get_environment("SEED"))
	var c := Customization.random(rng)
	c.display_name = "Seed %s" % OS.get_environment("SEED")
	root.show_look(c)
