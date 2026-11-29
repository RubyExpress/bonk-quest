extends SceneTree
## Soak test: one full practice Brawl round with 12 fighters. Prints pickups taken, lives used,
## the result, and physics frame cost.
func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var b: Node = load("res://modes/brawl.tscn").instantiate()
	root.add_child(b)
	while not b.started:
		await process_frame
	var taken := {}
	var lives_used := [0]
	for f in b.fighters():
		f.picked_up.connect(func(k, _w): taken[k] = taken.get(k, 0) + 1)
	var t := 0.0
	var samples: Array[float] = []
	var worst := 0.0
	var dead_seen := {}
	while t < 230.0 and not b._over:
		await physics_frame
		t += 1.0 / 60.0
		var ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		samples.append(ms)
		worst = maxf(worst, ms)
		if ms > 25.0:
			print("SPIKE t=%.2f %.1f ms" % [t, ms])
		for f in b.fighters():
			if f.is_dead() and not dead_seen.has(f):
				dead_seen[f] = true
			elif not f.is_dead() and dead_seen.has(f):
				dead_seen.erase(f)
				lives_used[0] += 1
		if int(t * 60.0) % 1800 == 0:
			print("t=%.0f alive=%d ring=%.0f" % [t, b.living_fighters().size(), b.ring.radius_at(b.match_time)])
	var avg := 0.0
	for s in samples:
		avg += s
	avg /= maxf(samples.size(), 1)
	print("RESULT over=%s t=%.0f winner=%s draw=%s" % [b._over, t, b.last_result.get("winner", "-"), b.last_result.get("draw", "-")])
	print("PICKUPS %s  COMEBACKS %d" % [taken, lives_used[0]])
	print("PHYSICS avg %.2f ms  worst %.2f ms" % [avg, worst])
	quit()
