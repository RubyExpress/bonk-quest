extends TestCase


func test_last_standing_wins() -> void:
	var r := BrawlRules.result(["Jake"])
	assert_true(r.done)
	assert_eq(r.winner, "Jake")
	assert_true(not r.draw)
	assert_eq(BrawlRules.banner(r), "WINNER WINNER BEAN DINNER: Jake")


func test_still_fighting() -> void:
	assert_true(not BrawlRules.result(["A", "B"]).done)


func test_simultaneous_death_is_draw() -> void:
	var r := BrawlRules.result([])
	assert_true(r.done)
	assert_true(r.draw)
	assert_eq(BrawlRules.banner(r), "DRAW. Everyone lost.")


func test_bot_names_are_unique_and_prefixed() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var names := BrawlRules.bot_names(7, rng)
	assert_eq(names.size(), 7)
	var seen := {}
	for n in names:
		assert_true(n.begins_with("Bot "), n)
		assert_true(not seen.has(n), "duplicate " + n)
		seen[n] = true
