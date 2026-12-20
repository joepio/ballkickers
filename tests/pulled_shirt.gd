extends SceneTree
## The scorer's shirt over the head in a replay: shown, covers the face, and
## leaves nobody undressed. With --shots=DIR it also saves pictures.
var failures := 0

func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ", label)
	else:
		push_error("FAIL: " + label)
		failures += 1

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var shots := ""
	for arg in OS.get_cmdline_user_args(): if arg.begins_with("--shots="): shots = arg.trim_prefix("--shots=")
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.sound_enabled = false
	game.set_physics_process(false)
	game.menu = false
	game.sim.setup(0, false, 31, 600, true)
	game.sim.chaos.level = 0
	for frame in 60 * 120:
		var live: bool = game.sim.phase == "play"
		game.sim.step(1.0 / 60)
		if game.sim.phase == "kickoff": game.replay.clear()
		elif live: game.replay.record(game.sim)
		if game.sim.phase == "goal": break
	var r = game.replay
	check(r.start(game.sim) and r.scorer_index >= 0, "a goal with a scorer is replayed")
	var with := 0
	for i in 400:
		r.plan_reactions()
		if r.shirt: with += 1
	check(with > 80 and with < 280, "now and then, not every time (%d of 400)" % with)
	while not r.shirt: r.plan_reactions()
	r.cursor = r.clip.size() - 1
	game.hit_stop = 0.0
	r.stage = "react"
	r.stage_time = 0.0
	r.apply(game.sim, r.clip.size() - 1)
	game.sim.phase = "goal"
	var body: Node3D = game.athletes[r.scorer_index].get_node("Body")
	var next := 0
	var times := [.3, .7, 1.2, 2.0, 2.8]
	while r.shot() == "scorer":
		r.advance(game.sim, 1.0 / 60, func(_e): pass)
		if r.shirt_time() < 0: break
		game._process(1.0 / 60)
		if next < times.size() and r.stage_time >= times[next]:
			var covered: bool = times[next] > .9
			check(body.get_node("PulledShirt").visible and body.get_node("Bare").visible and not body.get_node("Torso").visible, "shirt on its way at %.1f s" % times[next])
			if covered: check(not body.get_node("EyeL").visible and not body.get_node("Hair").visible, "the face is hidden at %.1f s" % times[next])
			if shots != "":
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/shirt%d.png" % [shots, next])
			next += 1
	check(next == times.size(), "the close-up lasts long enough")
	r.skip()
	while r.advance(game.sim, 1.0 / 60, func(_e): pass): game._process(1.0 / 60)
	game._process(1.0 / 60)
	for athlete in game.athletes:
		var b: Node3D = athlete.get_node("Body")
		if not (b.get_node("Torso").visible and b.get_node("EyeL").visible and b.get_node("Hair").visible and b.get_node("Badge").visible and not b.get_node("PulledShirt").visible and not b.get_node("Bare").visible):
			check(false, "everyone is dressed after the replay")
	check(body.position.x == 0 and body.position.z == 0, "the scorer is back in place")
	print("PULLED_SHIRT_RESULT ", failures, " failures")
	game.free()
	quit(1 if failures else 0)
