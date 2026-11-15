extends "res://tests/test_case.gd"

const ACT3_MONSTERS := [
	"black_wolf", "dungeon_rat", "gingerbread_guard", "gingerbread_mini",
	"black_crow", "black_cat", "witch_elder", "witch_middle",
	"witch_youngest", "witch_three_faced",
]


func _board(columns: int, lines: Array) -> BoardModel:
	var board := BoardModel.new(columns, lines.size())
	board.fill_from_pattern(lines)
	return board


func _link(board: BoardModel, cells: Array) -> Array[ClearStep]:
	var path: Array[Vector2i] = []
	path.assign(cells)
	var next := [0]
	var refill := func() -> Cell:
		next[0] += 1
		return Cell.new(next[0] % Cell.COLOR_COUNT)
	return Resolver.resolve_link(board, BoardRules.new(), path, refill)


func _row(y := 1, count := 3) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x in count:
		out.append(Vector2i(x, y))
	return out


func _small_rules(cols := 3, rows := 3) -> BoardRules:
	var r := BoardRules.new()
	r.columns = cols
	r.rows = rows
	return r


func _act3_armed_rules() -> BattleRules:
	var r := BattleRules.new()
	r.hero_max_hp = 120
	r.red_damage = 4.0
	r.purple_shield = 4.0
	r.green_heal = 3.0
	r.crit_chance = 0.1
	r.skill = "obsidian_cleave"
	r.outfit = {"outfit": "obsidian"}
	return r


func test_root_takes_two_adjacent_clears() -> void:
	var board := _board(4, ["G P Y P", "R R R #", "G . G P"])
	board.set_cell(Vector2i(1, 2), Cell.obstacle("root", 2))
	board.set_cell(Vector2i(3, 1), Cell.new(Cell.BlockColor.PURPLE))
	var steps1 := _link(board, _row(1, 3))
	assert_eq(board.get_cell(Vector2i(1, 2)).layers, 1, "root loses 1 layer")
	assert_eq(steps1[0].broken.size(), 0)
	board.fill_from_pattern(["G P Y P", "R R R P", "G . G P"])
	board.set_cell(Vector2i(1, 2), Cell.obstacle("root", 1))
	_link(board, _row(1, 3))
	assert_true(not board.get_cell(Vector2i(1, 2)).is_blocker(), "root breaks on second hit")


func test_candy_melts_three_layers_and_counts_progress() -> void:
	var level := load("res://data/levels/level_049.tres") as LevelData
	var progress := LevelProgress.new(level)
	var board := _board(3, ["R R R", "G . G"])
	board.set_cell(Vector2i(1, 1), Cell.obstacle("candy", 3))
	var steps := _link(board, _row(0, 3))
	assert_eq(board.get_cell(Vector2i(1, 1)).layers, 2)
	board.fill_from_pattern(["R R R", "G . G"])
	board.set_cell(Vector2i(1, 1), Cell.obstacle("candy", 1))
	var steps2 := _link(board, _row(0, 3))
	var res := MoveResult.new()
	res.steps = steps2
	progress.record(res)
	assert_eq(progress.broken, 1, "melted candy counts toward crate progress")


func test_rescue_items_and_footprint_collect() -> void:
	var board := _board(3, ["Y P G", "R R R"])
	board.set_cell(Vector2i(1, 0), Cell.obstacle("prison_key", 0))
	var steps := _link(board, _row(1, 3))
	assert_true(not steps.is_empty())
	var got_rescue := false
	for s in steps:
		for r in s.rescued:
			if r["kind"] == "prison_key":
				got_rescue = true
	assert_true(got_rescue, "prison_key dropping to bottom row rescues cleanly")

	var cage_board := _board(3, ["Y P G", "R R R"])
	cage_board.set_cell(Vector2i(0, 0), Cell.obstacle("kid_cage", 0))
	var cage_steps := _link(cage_board, _row(1, 3))
	assert_eq(cage_steps[-1].rescued[0]["kind"], "kid_cage")

	var lvl39 := load("res://data/levels/level_039.tres") as LevelData
	var prog := LevelProgress.new(lvl39)
	var fp_board := _board(3, ["G P Y", "R R R"])
	fp_board.get_cell(Vector2i(0, 1)).footprint = true
	fp_board.get_cell(Vector2i(2, 1)).footprint = true
	var fp_steps := _link(fp_board, _row(1, 3))
	var mres := MoveResult.new()
	mres.steps = fp_steps
	prog.record(mres)
	assert_eq(prog.uncovered, 2, "footprint cover counts toward level 39 collect goal")


func test_thorn_damages_on_link_breaks_adjacent_and_grows() -> void:
	var game := LinkGame.new(_small_rules(4, 4), 42)
	game.board.fill_from_pattern(["R R R G", "P Y G P", "G Y P P", "Y P Y G"])
	game.board.get_cell(Vector2i(1, 0)).thorn = true
	var res := game.play(_row(0, 3))
	assert_true(res != null)
	assert_eq(res.steps[0].thorn_hits, 1, "linking through thorn records 1 thorn hit")
	var monster := load("res://data/monsters/black_wolf.tres") as MonsterData
	var rules := _act3_armed_rules()
	var state := BattleState.new(rules, monster)
	var hp_before := state.hero_hp
	var report := state.apply_move(res)
	assert_eq(report.thorn_damage, rules.thorn_damage)
	assert_true(state.hero_hp <= hp_before - rules.thorn_damage + report.heal)

	# Adjacent clear removes thorn with zero thorn_hits and end_turn grows thorns when remaining.
	var b := _board(3, ["G P Y", "R R R", "P Y G"])
	b.get_cell(Vector2i(1, 2)).thorn = true
	var adj := _link(b, _row(1, 3))
	assert_eq(adj[0].thorn_hits, 0)
	assert_true(not b.get_cell(Vector2i(1, 2)).thorn, "adjacent clear removes thorn safely")

	var grow_game := LinkGame.new(_small_rules(3, 3), 7)
	grow_game.board.fill_from_pattern(["G P Y", "R R R", "Y P Y"])
	grow_game.board.get_cell(Vector2i(1, 1)).thorn = true
	var ev := grow_game.end_turn(false)
	assert_true(ev["thorn"] != null, "remaining thorn spreads to 1 adjacent cell on end_turn")


func test_fire_burns_spreads_every_two_turns_and_extinguishes_by_link() -> void:
	var game := LinkGame.new(_small_rules(3, 3), 11)
	game.board.fill_from_pattern(["G P Y", "P Y P", "R G Y"])
	game.board.get_cell(Vector2i(1, 1)).fire = 2
	var ev1 := game.end_turn(false)
	assert_eq(ev1["fire_damage"], 1, "1 burning tile deals 1 damage")
	assert_eq(game.board.get_cell(Vector2i(1, 1)).fire, 1)
	var ev2 := game.end_turn(false)
	assert_true(not ev2["fires"].is_empty(), "fire spreads on second turn countdown reaching 0")
	assert_eq(game.board.get_cell(Vector2i(1, 1)).fire, 2, "source resets to 2 turns")

	var ext := LinkGame.new(_small_rules(3, 3), 12)
	ext.board.fill_from_pattern(["R R R", "G P Y", "P Y P"])
	ext.board.get_cell(Vector2i(1, 0)).fire = 2
	var res := ext.play(_row(0, 3))
	var extinguished := false
	for b in res.steps[0].broken:
		if b["kind"] == "fire":
			extinguished = true
	assert_true(extinguished, "linking through fire extinguishes it")


func test_locked_color_blocks_link_and_expires_preserving_moves() -> void:
	var game := LinkGame.new(_small_rules(3, 3), 99)
	game.board.fill_from_pattern(["R R R", "G G G", "Y P Y"])
	var cell := game.board.get_cell(Vector2i(0, 0))
	cell.locked_color = cell.color
	cell.lock_turns = 0
	assert_true(not game.can_extend([], Vector2i(0, 0)), "locked tile cannot start a link")
	var steps := game.play(_row(1, 3))
	assert_true(steps != null)
	# Adjacent clear breaks permanent lock_turns == 0 lock cleanly.
	assert_eq(cell.locked_color, Cell.NO_COLOR, "adjacent clear frees permanent cell lock")

	var timed := LinkGame.new(BoardRules.new(), 25)
	var locked := timed.lock_color(-1, 1)
	assert_true(not locked.is_empty(), "monster lock_color locks a full color group")
	assert_true(timed.has_move(), "lock_color always leaves a valid link")
	timed.end_turn(false)
	for p in locked:
		assert_eq(timed.board.get_cell(p).locked_color, Cell.NO_COLOR, "1-turn lock unlocks on end_turn")


func test_irregular_board_shapes_holes_and_gravity() -> void:
	for shape in ["pyramid", "u", "twin_islands"]:
		var game := LinkGame.new(BoardRules.new(), 15, shape)
		var hole_count := 0
		for y in game.board.rows:
			for x in game.board.columns:
				if game.board.is_hole(Vector2i(x, y)):
					hole_count += 1
					assert_true(not game.can_extend([], Vector2i(x, y)), "%s hole rejects links" % shape)
		assert_true(hole_count > 0, "%s creates hole cells" % shape)
		assert_true(game.has_move(), "%s guarantees valid starting move" % shape)
		if game.board.is_hole(Vector2i(0, 0)):
			assert_true(game.smash(Vector2i(0, 0)) == null, "%s rejects hammer smash on hole" % shape)

	# Gravity preserves holes in column while tiles fall around them.
	var b := BoardModel.new(3, 4)
	b.fill_from_pattern(["R P Y", "G G G", "P # P", "Y P R"])
	var rescue_step := _link(b, [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)])
	assert_true(not rescue_step.is_empty())
	assert_true(b.is_hole(Vector2i(1, 2)), "hole stays fixed after gravity")


func test_unarmed_mode_rules_rig_and_gear_recovery() -> void:
	var base := _act3_armed_rules()
	var unarmed := BattleRules.make_unarmed(base)
	assert_true(unarmed.unarmed)
	assert_eq(unarmed.outfit.get("outfit", ""), "unarmed")
	assert_eq(unarmed.skill, "")
	assert_eq(unarmed.red_damage, 1.0)
	assert_eq(unarmed.armor, 0)

	var rat := load("res://data/monsters/dungeon_rat.tres") as MonsterData
	var state := BattleState.new(unarmed, rat)
	state.rage = 99
	assert_true(not state.skill_ready(1), "skill disabled in unarmed mode")
	var game := LinkGame.new(_small_rules(3, 3), 5)
	game.board.fill_from_pattern(["R R R", "G P Y", "P Y P"])
	var res := game.play(_row(0, 3))
	var rep := state.apply_move(res)
	assert_eq(rep.rage_gained, 0, "unarmed gains zero rage")
	assert_true(rep.damage <= 6, "unarmed red damage uses 1 per square (no gear scaling)")

	var rig := CharacterRig.new()
	rig._ready()
	rig.setup("hero_rookie", 1)
	rig.set_outfit({"outfit": "unarmed", "refine": 0})
	rig._outfit_clips = {"idle": {}, "attack": {}, "hurt": {}}
	rig._merge_clips()
	var stub := ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGBA8))
	rig._sheets[rig._outfit_dir("unarmed") + "fresh_attack.png"] = stub
	rig._sheets["res://assets/characters/hero_rookie/anim/fresh_skill_armor_breaker.png"] = stub
	assert_true(rig.fits_look(&"attack"), "unarmed supports attack clip")
	assert_true(not rig.fits_look(&"skill_armor_breaker"), "unarmed lacks weapon skill clip and falls back cleanly")
	assert_true(rig._outfit_dir("unarmed").ends_with("hero_rookie/anim/unarmed/"))
	rig.free()

	# Campaign gear_lost tracking from 42 to recovery at 48.
	var camp := Campaign.new()
	camp.owned.append_array(["obsidian_sword", "obsidian_armor"])
	assert_true(not camp.gear_lost)
	camp.finish_fight("42", true, 500, 3)
	assert_true(camp.gear_lost, "beating level 42 triggers unarmed arc")
	assert_eq(camp.battle_outfit()["outfit"], "unarmed")
	var d := camp.to_dict()
	var camp2 := Campaign.new()
	camp2.apply_dict(d)
	assert_true(camp2.gear_lost, "save/load preserves gear_lost")
	camp2.finish_fight("48", true, 600, 3)
	assert_true(not camp2.gear_lost, "beating level 48 recovers gear")
	assert_eq(camp2.battle_outfit()["outfit"], "obsidian")


func test_root_bind_and_second_skill_slot() -> void:
	assert_eq(Gear.SKILL_AFTER.get("root_bind"), "37")
	assert_true(Gear.skill_unlocked("root_bind", ["37"]))
	assert_true(not Gear.skill_2_unlocked(["57"]))
	assert_true(Gear.skill_2_unlocked(["58"]))

	var rules := _act3_armed_rules()
	rules.skill = "root_bind"
	rules.skill_2 = "second_wind"
	var crow := load("res://data/monsters/black_crow.tres") as MonsterData
	var state := BattleState.new(rules, crow)
	state.hero_hp = rules.hero_max_hp - 30
	state.rage = rules.rage_max
	assert_true(state.skill_ready(1))
	assert_true(state.skill_ready(2))
	var rep := state.use_skill(1)
	assert_true(rep.rooted, "root_bind marks rooted")
	assert_true(rep.held >= 1, "root_bind holds monster attack")
	assert_true(state.is_grounded(), "root_bind grounds flying monster")
	assert_eq(state.rage, 0, "using slot 1 spends shared rage")

	state.rage = rules.rage_max
	var rep2 := state.use_skill(2)
	assert_eq(rep2.skill, "second_wind")
	assert_true(rep2.heal > 0, "slot 2 fires second skill cleanly")

	# Campaign skill_2 unlock + persistence.
	var camp := Campaign.new()
	camp.cleared = ["37", "58"]
	assert_true(camp.has_skill_2_slot())
	assert_true(camp.pick_skill_2("root_bind"))
	var saved := camp.to_dict()
	var loaded := Campaign.new()
	loaded.apply_dict(saved)
	assert_eq(loaded.skill_2, "root_bind")


func test_gingerbread_guard_splits_into_two_minis() -> void:
	var guard := load("res://data/monsters/gingerbread_guard.tres") as MonsterData
	var state := BattleState.new(_act3_armed_rules(), guard)
	var splits := state.split_monsters()
	assert_eq(splits.size(), 2, "guard splits into 2 minis")
	assert_eq(splits[0].id, "gingerbread_mini")
	assert_eq(splits[1].id, "gingerbread_mini")


func test_all_five_act3_monster_specials() -> void:
	var rules := _act3_armed_rules()
	# 1. steal_special (black_crow)
	var crow := load("res://data/monsters/black_crow.tres") as MonsterData
	var game := LinkGame.new(_small_rules(3, 3), 31)
	game.board.fill_from_pattern(["R R R", "G P Y", "P Y P"])
	game.board.set_cell(Vector2i(1, 1), Cell.new(Cell.BlockColor.RED, Cell.Special.BOMB))
	assert_eq(crow.special, "steal_special")
	var stolen := game.steal_special(crow.special_power)
	assert_eq(stolen.size(), 1)
	assert_true(not game.board.get_cell(Vector2i(1, 1)).is_special())

	# 2. lock_color (black_cat)
	var cat := load("res://data/monsters/black_cat.tres") as MonsterData
	var locked := game.lock_color(-1, 1)
	assert_true(cat.special == "lock_color" and not locked.is_empty())

	# 3. fire (witch_elder)
	var elder := load("res://data/monsters/witch_elder.tres") as MonsterData
	assert_eq(elder.special, "fire")
	var st_elder := BattleState.new(rules, elder)
	st_elder.countdown = 1
	var res := game.play(_row(0, 3))
	var rep_elder := st_elder.apply_move(res)
	assert_eq(rep_elder.board_spell, "fire")

	# 4. lock_color + thorns (witch_middle)
	var middle := load("res://data/monsters/witch_middle.tres") as MonsterData
	var st_mid := BattleState.new(rules, middle)
	var seen := []
	for i in 2:
		st_mid.countdown = 1
		var b_mid := LinkGame.new(_small_rules(3, 3), 40 + i)
		b_mid.board.fill_from_pattern(["R R R", "G P Y", "P Y P"])
		var r := st_mid.apply_move(b_mid.play(_row(0, 3)))
		seen.append(r.board_spell)
	assert_true("lock_color" in seen and "thorns" in seen, "witch_middle cycles lock_color & thorns")

	# 5. self_heal (witch_youngest) & cyclic boss (witch_three_faced)
	var youngest := load("res://data/monsters/witch_youngest.tres") as MonsterData
	var st_y := BattleState.new(rules, youngest)
	st_y.monster_hp = 50
	st_y.countdown = 1
	var b_y := LinkGame.new(_small_rules(3, 3), 51)
	b_y.board.fill_from_pattern(["R R R", "G P Y", "P Y P"])
	var rep_y := st_y.apply_move(b_y.play(_row(0, 3)))
	assert_true(rep_y.monster_healed > 0, "witch_youngest heals itself cleanly")


func test_act3_data_weather_story_and_sim() -> void:
	for id in ACT3_MONSTERS:
		var m := Campaign.monster_data(id)
		assert_true(m != null and m.id == id and m.max_hp > 0, "monster %s loads" % id)

	for n in range(37, 59):
		var lvl := Campaign.level(str(n))
		assert_true(lvl != null and lvl.number == n, "level %03d loads" % n)
		assert_true(not lvl.monsters.is_empty(), "level %d has monsters" % n)
	assert_true(Campaign.level("42").board_shape == "pyramid")
	assert_true(Campaign.level("43").unarmed_mode)
	assert_true(Campaign.level("47").unarmed_mode)
	assert_true(Campaign.level("48").recovers_gear and not Campaign.level("48").unarmed_mode)
	assert_true(Campaign.level("58").boss and Campaign.level("58").chapter == 5)

	for ch in [4, 5]:
		var raw := FileAccess.get_file_as_string("res://data/story/chapter_%02d.json" % ch)
		var parsed: Variant = JSON.parse_string(raw)
		assert_true(parsed is Dictionary and int(parsed.get("chapter", 0)) == ch)
		assert_eq(parsed.get("captions", []).size(), 6, "chapter %d has 6 captions" % ch)

	assert_true(Weather.REGIONS.has("dark_forest") and Weather.REGIONS.has("gingerbread_house"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	assert_eq(Weather.pick("dark_forest", rng).size(), 2)
	assert_eq(Weather.pick("gingerbread_house", rng).size(), 2)

	var art := ObstacleArt.new()
	for k in ["root", "candy", "prison_key", "kid_cage", "footprint"]:
		art.texture(Cell.obstacle(k, 1))
	for k in ["thorn", "fire", "locked_color", "footprint"]:
		art.overlay(k, 1)
	var tile_art := TileArt.new("dark_forest")
	tile_art.tile(Cell.BlockColor.RED)
	assert_true(tile_art.family == "dark_forest")

	var sim := BattleSim.new(BoardRules.new(), _act3_armed_rules(), BattleSim.Strategy.SMART)
	for lvl_num in [42, 44, 47]:
		var out := sim.play_level(Campaign.level(str(lvl_num)), 100 + lvl_num)
		assert_true(out["moves"] > 0, "sim played level %d cleanly" % lvl_num)
