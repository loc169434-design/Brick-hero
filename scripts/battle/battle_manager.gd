class_name BattleManager
extends Node

## The fight is won and the player tapped on: back to the map with `gold` in the purse.
signal fight_over(won: bool, gold: int)
## A booster was used up; `boosters` already counts one less.
signal booster_used(id: String)
## Player pressed the top Pause button during battle.
signal pause_requested
## Runs the fights in order: feeds each finished move to the BattleState, shows the result
## above the board, makes the board's tiles react, and ends the board when a fight is decided.
## The skill bar's button spends a full rage bar on the hero skill, between moves, and the
## booster bar's buttons spend the boosters the hero brought (Boosters).
## Winning moves on to the next encounter; losing retries the same one.
##
## On the campaign map (`return_to_map`), a won fight ends with fight_over instead of moving
## on, and the hero starts with `starting_gold` in the purse.

## Below this much health after a hit, the monster's tiles sweat out a close call (near_miss).
const NEAR_MISS_HEALTH := 0.15
## Below this much health, the hero is close enough to losing for the tiles to gloat.
const GLOAT_HEALTH := 0.3
## Seconds after the move until the thrown rock lands on the board.
const ROCK_LANDS := 1.0
## A time bomb going off hurts the hero this much; each poison toad on the board spits this.
const BOMB_DAMAGE := 10
const TOAD_SPIT := 1
const BOMB_TIMER := 3
## Moves the hero stays a toad, and the sword a broom.
const TOAD_TURNS := 2
const BROOM_TURNS := 2
## Gold a thief takes for each of its marks still on the board.
const STEAL_PER_MARK := 2
## Extra damage when the witch throws one of the hero's own specials at them: it goes off.
const LIFT_SPECIAL_BONUS := 8

@export var board: BoardView
@export var battle_view: BattleView
## Shakes the screen when the board or the fight reports an impact. Optional.
@export var feel: ScreenFeel
## The rage bar and skill button. Optional.
@export var skill_bar: SkillBar
## The booster buttons. Optional.
@export var booster_bar: BoosterBar
## Fought in order: the training scarecrow, then the Shield Orc, and so on.
@export var encounters: Array[MonsterData] = []
@export var rules: BattleRules
## Tapping after a win sends fight_over instead of starting the next encounter.
@export var return_to_map := false
## Gold in the hero's purse when a fight starts.
@export var starting_gold := 0
## The level being played, if any: its goals, move limit, board and waves (see LevelData).
## `encounters` then holds its monsters.
@export var level: LevelData

var progress: LevelProgress
## Boosters the hero carries, by Boosters id: the campaign's bag, shared, so what's used here is
## gone from it. Played on its own the fight brings a few of each to try.
var boosters := {"hammer": 2, "shuffle": 2, "potion": 2, "opening_bombs": 2}
## How many of each were used this fight (at most Boosters.PER_FIGHT).
var _used := {}
## The monster fell but the level goes on with the next one (or its next form).
var _next_up := false

var state: BattleState
var encounter_index := 0
var _advance_on_restart := false
var _base_rules: BattleRules
var _base_encounters: Array[MonsterData] = []
var _pause_layer: CanvasLayer
var _pause_button: Button
var _base_skill_y := 1700.0
var _base_booster_y := 1706.0


func _ready() -> void:
	_base_rules = rules
	_base_encounters = encounters.duplicate()
	if skill_bar:
		_base_skill_y = skill_bar.position.y
	if booster_bar:
		_base_booster_y = booster_bar.position.y
	board.move_finished.connect(_on_move_finished)
	board.smashed.connect(_on_smashed)
	if booster_bar:
		booster_bar.pressed.connect(_on_booster_pressed)
	board.restarted.connect(_on_restarted)
	if feel:
		board.impact.connect(feel.impact)
		battle_view.impact.connect(feel.impact)
		battle_view.slow_motion.connect(feel.slow_motion)
	board.orb_targets = battle_view.orb_targets()
	battle_view.tile_thrown.connect(board.throw_lifted)
	if skill_bar:
		skill_bar.pressed.connect(_on_skill_pressed.bind(1))
		if skill_bar.has_signal("second_pressed"):
			skill_bar.second_pressed.connect(_on_skill_pressed.bind(2))
	_build_pause_hud()
	_apply_safe_area()
	var viewport := get_viewport()
	if viewport:
		viewport.size_changed.connect(_apply_safe_area)
	_start()


func _build_pause_hud() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.layer = 5
	add_child(_pause_layer)
	_pause_button = Button.new()
	_pause_button.text = "⏸"
	_pause_button.size = Vector2(72, 72)
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.add_theme_font_size_override("font_size", 34)
	_pause_button.add_theme_color_override("font_color", MapView.PAPER)
	for s_name in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(MapView.INK, 1.0 if s_name == "pressed" else 0.85)
		style.border_color = MapView.GOLD
		style.set_border_width_all(3)
		style.set_corner_radius_all(36)
		_pause_button.add_theme_stylebox_override(s_name, style)
	_pause_button.pressed.connect(_on_pause_pressed)
	_pause_layer.add_child(_pause_button)


func _apply_safe_area() -> void:
	var margins := SafeArea.current()
	var top_y := SafeArea.hud_top(BattleView.HERO_BAR.y, 8.0, margins)
	if _pause_button:
		_pause_button.position = Vector2(BattleView.SIZE.x - 72.0 - 20.0 - float(margins["right"]), top_y + 84.0)
	var lift := maxf(0.0, float(margins["bottom"]) - 28.0)
	if skill_bar:
		skill_bar.position.y = _base_skill_y - lift
	if booster_bar:
		booster_bar.position.y = _base_booster_y - lift
	if battle_view and battle_view._overlay:
		battle_view._overlay.queue_redraw()
		board.orb_targets = battle_view.orb_targets()


func _on_pause_pressed() -> void:
	if state == null:
		return
	Sfx.play(&"tick")
	if pause_requested.get_connections().size() > 0:
		pause_requested.emit()
		return
	var shell := MobileShell.instance()
	if shell == null:
		return
	var tree := get_tree()
	if tree:
		tree.paused = true
	shell.open_pause(
		func() -> void:
			if is_inside_tree():
				get_tree().paused = false,
		func() -> void:
			if is_inside_tree():
				get_tree().paused = false
			if return_to_map:
				fight_over.emit(state.outcome == BattleState.Outcome.WON, state.gold),
		return_to_map
	)


## The booster buttons light up and dim as the board gets busy and free again.
func _process(_delta: float) -> void:
	if state:
		_show_boosters()


func monster() -> MonsterData:
	return encounters[encounter_index]


## How the monster's faces on the board answer a move that left the fight going, as
## [clip, how many tiles], or [&"", 0] for none. Themes without the clip just skip it.
static func board_reaction(report: TurnReport, state: BattleState) -> Array:
	if report.monster_attack > 0 and state.hero_health() < GLOAT_HEALTH:
		return [&"gloat", 1]
	if report.damage > 0:
		if state.monster_health() <= NEAR_MISS_HEALTH:
			return [&"near_miss", 2]
		return [&"hurt", 2]
	if report.shield_damage == 0 and state.monster.counterattacks and not report.skill:
		# Only green and yellow: nothing that hurts it, so it laughs.
		return [&"taunt", 2]
	return [&"", 0]


func _on_restarted() -> void:
	if return_to_map and _advance_on_restart:
		fight_over.emit(true, state.gold)
		return
	_start()


func _start() -> void:
	if _advance_on_restart:
		encounter_index = (encounter_index + 1) % maxi(encounters.size(), 1)
		_advance_on_restart = false
	if not _base_encounters.is_empty():
		encounters = _base_encounters.duplicate()
	if level:
		encounter_index = 0
		if _base_rules:
			rules = BattleRules.make_unarmed(_base_rules) if level.unarmed_mode else _base_rules
	elif _base_rules:
		rules = _base_rules
	state = BattleState.new(rules, monster())
	state.rng.randomize()
	var sky := Weather.pick(monster().background, state.rng, level.times if level else PackedStringArray(), level.weathers if level else PackedStringArray())
	state.time_of_day = sky[0]
	state.weather = sky[1]
	state.gold = starting_gold
	board.set_tile_theme(monster().tile_theme)
	board.locked = false
	_next_up = false
	if level:
		progress = LevelProgress.new(level)
		if level.hero_hp > 0:
			state.hero_hp = level.hero_hp
		board.prepare(level.board_seed, _set_up_board, level.board_shape)
		battle_view.show_goal(progress)
	battle_view.show_state(state)
	if skill_bar:
		skill_bar.show_state(state)
	_used.clear()
	board.hammer_armed = false
	_show_boosters()
	_show_hint()


# --- boosters ----------------------------------------------------------------

## Whether booster `id` can go off now: there's one left, this fight hasn't used too many, the
## fight is on and the board is free. Each has its own condition on top.
func booster_ready(id: String) -> bool:
	if int(boosters.get(id, 0)) <= 0 or int(_used.get(id, 0)) >= Boosters.PER_FIGHT:
		return false
	if state.outcome != BattleState.Outcome.ONGOING or _next_up:
		return false
	match id:
		"potion":
			return state.hero_hp < rules.hero_max_hp
		"opening_bombs":
			return state.moves == 0 and int(_used.get(id, 0)) == 0 and board.can_act()
	return board.can_act()


func _on_booster_pressed(id: String) -> void:
	if id == "hammer" and board.hammer_armed:
		board.hammer_armed = false
		_show_boosters()
		return
	if not booster_ready(id) or not board.path.is_empty():
		booster_bar.refuse(id)
		return
	match id:
		"hammer":
			board.hammer_armed = true
		"shuffle":
			if board.shuffle_tiles():
				_spend(id)
		"opening_bombs":
			if board.place_opening_specials():
				_spend(id)
		"potion":
			var fight := state
			board.locked = true
			while battle_view.is_playing():
				await get_tree().process_frame
			if fight != state or not booster_ready(id):
				board.locked = false
				_show_boosters()
				return
			_spend(id)
			var report := state.drink_potion(Boosters.POTION_HEAL)
			_show_boosters()
			await battle_view.play_report(report)
			if fight == state:
				board.locked = false
	_show_boosters()


## The hammer came down: its squares act like a move's, without being one.
func _on_smashed(result: MoveResult) -> void:
	_spend("hammer")
	var report := state.apply_move(result, true)
	if level:
		progress.record(result, false)
		_judge(report)
	battle_view.play_report(report)
	if skill_bar:
		skill_bar.refresh()
	_settle(report)
	_show_boosters()


func _spend(id: String) -> void:
	boosters[id] = maxi(int(boosters.get(id, 0)) - 1, 0)
	_used[id] = int(_used.get(id, 0)) + 1
	booster_used.emit(id)


func _show_boosters() -> void:
	if not booster_bar:
		return
	var usable := {}
	for id: String in Boosters.ORDER:
		usable[id] = booster_ready(id) or (id == "hammer" and board.hammer_armed)
	booster_bar.armed = "hammer" if board.hammer_armed else ""
	booster_bar.show_counts(boosters, usable)


func _on_move_finished(result: MoveResult) -> void:
	var report := state.apply_move(result)
	_board_turn(result, report)
	if report.board_spell:
		_cast(report)
	# The witch takes hold of a tile a move before she throws it.
	if state.outcome == BattleState.Outcome.ONGOING and state.attacks_next_move() and state.coming_spell() == "lift":
		board.mark_lift()
	if level:
		progress.record(result)
		_judge(report)
	battle_view.play_report(report)
	if report.rock_thrown:
		_throw_rock()
	if skill_bar:
		skill_bar.refresh()
	_settle(report)
	_show_boosters()


## The skill goes off only between moves, with the bar full. It waits for the last move to finish
## playing out above the board, and the board waits for the skill.
func _on_skill_pressed(slot := 1) -> void:
	if not state.skill_ready(slot) or not board.can_act() or not board.path.is_empty():
		skill_bar.refuse()
		return
	var fight := state
	board.locked = true
	while battle_view.is_playing():
		await get_tree().process_frame
	if fight != state or not state.skill_ready(slot):
		board.locked = false
		return
	var report := state.use_skill(slot)
	if level:
		_judge(report)
	skill_bar.refresh()
	_settle(report)
	await battle_view.play_report(report)
	if fight == state:
		board.locked = false


## The board's turn after the move: bombs and potions that ran out go off, poison toads spit,
## mud creeps. What hurts the hero comes off their health now, before the fight is judged.
func _board_turn(result: MoveResult, report: TurnReport) -> void:
	var mud_hit := false
	for step in result.steps:
		for b in step.broken:
			mud_hit = mud_hit or b["kind"] == "mud"
	var events := board.end_turn(mud_hit)
	report.board_damage = events["bombs"].size() * BOMB_DAMAGE + events["toads"] * TOAD_SPIT + int(events.get("fire_damage", 0))
	if not events["potions"].is_empty() and state.outcome == BattleState.Outcome.ONGOING:
		state.toad_turns = TOAD_TURNS
		report.turned_toad = true
	if report.board_damage > 0 and state.outcome == BattleState.Outcome.ONGOING:
		state.hero_hp = maxi(state.hero_hp - report.board_damage, 0)
		if state.hero_hp == 0:
			state.outcome = BattleState.Outcome.LOST
			report.outcome = state.outcome


## A monster's spell on the board (TurnReport.board_spell). Curses on the hero take hold at
## once; what lands on the board waits for the attack to play out.
func _cast(report: TurnReport) -> void:
	var power := state.monster.special_power
	match report.board_spell:
		"lift":
			_lift(report)
			return
		"broom":
			state.broom_turns = BROOM_TURNS
			report.broomed = true
			return
		"marks":
			var marks := board.game.count(func(c: Cell) -> bool: return c.marked)
			report.stolen = mini(state.gold, marks * STEAL_PER_MARK)
			state.gold -= report.stolen
	var fight := state
	await get_tree().create_timer(ROCK_LANDS).timeout
	if fight != state:
		return
	match report.board_spell:
		"toads", "burp":
			for i in power:
				board.drop_obstacle("poison_toad", 1)
		"bomb":
			board.drop_obstacle("time_bomb", 1, BOMB_TIMER)
		"potion":
			board.drop_obstacle("potion_bottle", 1, 1)
		"web", "ice", "marks":
			board.cover("mark" if report.board_spell == "marks" else report.board_spell, power)
		"thorns":
			board.cover("thorn", power)
		"fire":
			board.cover("fire", power, 2)
		"lock_color":
			board.lock_color(-1, 1)
		"steal_special":
			board.steal_special(power)


## The witch throws the tile she took hold of. If the player cleared it first, the spell breaks:
## the attack misses. If it was one of the hero's specials, it goes off on them.
func _lift(report: TurnReport) -> void:
	if board.lift_square().x < 0:
		board.lift_cell = null
		report.lift_fizzled = true
		state.hero_hp = mini(state.hero_hp + report.monster_attack, rules.hero_max_hp)
		report.monster_attack = 0
		if state.outcome == BattleState.Outcome.LOST and state.hero_hp > 0:
			state.outcome = BattleState.Outcome.ONGOING
			report.outcome = state.outcome
		return
	report.lift_thrown = true
	if board.lift_cell.is_special():
		report.lift_special = true
		report.monster_attack += LIFT_SPECIAL_BONUS
		state.hero_hp = maxi(state.hero_hp - LIFT_SPECIAL_BONUS, 0)
		if state.hero_hp == 0:
			state.outcome = BattleState.Outcome.LOST
			report.outcome = state.outcome


## The Orc's rock lands on the board as it hits: a two-layer obstacle on a random tile.
func _throw_rock() -> void:
	var fight := state
	await get_tree().create_timer(ROCK_LANDS).timeout
	if fight == state:
		board.drop_obstacle("rock", 2)


func _set_up_board(game: LinkGame) -> void:
	if level.crates > 0:
		for p in game.place(level.obstacle, level.crates, level.crate_layers, level.crate_rows.x, level.crate_rows.y):
			if level.obstacle == "time_bomb":
				game.board.get_cell(p).timer = BOMB_TIMER + 2
	if level.cover_count > 0:
		game.cover(level.cover, level.cover_count, level.cover_layers)
	if level.rescue > 0:
		game.place(level.rescue_item, level.rescue, 0, 0, 1)


## Weighs a move against the level: a monster that falls with more to come makes way for the
## next, goals met win, the moves running out lose. Monsters of a level that isn't about
## beating them can't fall.
func _judge(report: TurnReport) -> void:
	var down := state.outcome == BattleState.Outcome.WON
	if down and not level.kill:
		state.monster_hp = maxi(state.monster_hp, 1)
		state.outcome = BattleState.Outcome.ONGOING
		down = false
	var has_splits := not state.split_monsters().is_empty()
	var more := state.monster.next_phase != "" or has_splits or encounter_index < encounters.size() - 1
	if down and more:
		_next_up = true
		# A boss changing form or splitting isn't knocked out.
		if state.monster.next_phase or has_splits:
			report.outcome = BattleState.Outcome.ONGOING
	elif state.outcome != BattleState.Outcome.LOST and progress.goals_met(down):
		state.outcome = BattleState.Outcome.WON
	elif state.outcome == BattleState.Outcome.ONGOING and progress.out_of_turns():
		state.outcome = BattleState.Outcome.LOST
	report.outcome = state.outcome if not _next_up else report.outcome
	battle_view.show_goal(progress)


## The next monster of the level steps in once the last blow has played out. The hero keeps
## their health, gold and rage.
func _bring_on_next() -> void:
	var fight := state
	board.locked = true
	while battle_view.is_playing():
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	if fight != state:
		return
	var next: MonsterData
	var splits := state.split_monsters()
	if state.monster.next_phase:
		await battle_view.play_transform()
		if fight != state:
			return
		next = load("res://data/monsters/%s.tres" % state.monster.next_phase)
	else:
		if not splits.is_empty():
			for i in splits.size():
				encounters.insert(encounter_index + 1 + i, splits[i])
		encounter_index += 1
		next = monster()
	var carried := state
	state = BattleState.new(rules, next)
	state.rng.randomize()
	state.hero_hp = carried.hero_hp
	state.gold = carried.gold
	state.rage = carried.rage
	# The same sky hangs over the whole level.
	state.time_of_day = carried.time_of_day
	state.weather = carried.weather
	# The drum keeps beating for whoever steps in next.
	state.tempo = carried.tempo
	state.countdown = state.attack_every()
	_next_up = false
	battle_view.show_state(state)
	battle_view.show_goal(progress)
	if skill_bar:
		skill_bar.show_state(state)
	Sfx.play(&"warn")
	board.locked = false


## After a move or a skill: the next hint, and the end of the fight or the tiles' reaction.
func _settle(report: TurnReport) -> void:
	_show_hint()
	if _next_up:
		_bring_on_next()
		return
	match state.outcome:
		BattleState.Outcome.WON:
			_advance_on_restart = true
			var last := encounter_index == encounters.size() - 1
			if return_to_map:
				board.finish(true, "chạm để về bản đồ")
			else:
				board.finish(true, "chạm để chơi lại từ đầu" if last else "chạm để gặp đối thủ tiếp theo")
		BattleState.Outcome.LOST:
			board.finish(false, "chạm để đánh lại")
		_:
			var reaction := board_reaction(report, state)
			if reaction[1] > 0:
				board.play_reaction(reaction[0], reaction[1])


func _show_hint() -> void:
	# The tutorial lines belong to the very first level, not to every fight with a dummy.
	var hints := monster().hints if level == null or level.number == 1 else PackedStringArray()
	var ongoing := state.outcome == BattleState.Outcome.ONGOING
	battle_view.show_hint(hints[state.moves] if ongoing and state.moves < hints.size() else "")
