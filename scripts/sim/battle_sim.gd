class_name BattleSim
extends RefCounted
## A bot that plays whole fights on the real rules (LinkGame + BattleState), with no nodes,
## so thousands of fights run headless and the balance numbers can be judged by measurement.
## Run it with tests/sim_balance.gd.

enum Strategy {
	## Picks any link, of any length: a player who doesn't plan.
	RANDOM,
	## Always the longest link on the board, whatever its color.
	LONGEST,
	## Long links of the color the fight needs: purple while there's shield, green when hurt,
	## red otherwise, and links that run through specials.
	SMART,
}

const STRATEGY_NAMES := ["ngẫu nhiên", "nối dài nhất", "chơi khôn"]
## A fight still going after this many moves is called off and counted as neither.
const MAX_MOVES := 80
## Squares tried per move when searching for links; keeps a move to a few milliseconds.
const SEARCH_BUDGET := 6000
## Longer links than this aren't searched for.
const MAX_LINK := 12

const BOMB_DAMAGE := 10
const TOAD_SPIT := 1
const BOMB_TIMER := 3

var board_rules: BoardRules
var battle_rules: BattleRules
var strategy: Strategy

var _rng := RandomNumberGenerator.new()
var _budget := 0
var _active_level: LevelData


func _init(p_board_rules: BoardRules, p_battle_rules: BattleRules, p_strategy: Strategy) -> void:
	board_rules = p_board_rules
	battle_rules = p_battle_rules
	strategy = p_strategy


## Plays one fight to the end and returns what happened:
## { outcome, moves, hero_hp, gold, rounds, auto_moves, max_chain, damage, auto_damage,
##   first_hit, specials_made, specials_fired, reshuffles, link_squares, auto_squares,
##   skills, first_skill }
## `auto` means the rounds after the link itself: lines that cleared on their own.
## Every bot uses the hero skill as soon as it's ready (see wants_skill); `first_skill` is the
## number of moves played before the first one, -1 if it never came.
func play_fight(monster: MonsterData, seed_value: int) -> Dictionary:
	var game := LinkGame.new(board_rules, seed_value)
	var list: Array[MonsterData] = [monster]
	return _run_session(game, list, battle_rules, null, seed_value)


## Plays a full `LevelData` (board shape, obstacles, covers, unarmed mode, waves & splits).
func play_level(level: LevelData, seed_value: int) -> Dictionary:
	var board_seed := level.board_seed if level.board_seed > 0 else seed_value
	var game := LinkGame.new(board_rules, board_seed, level.board_shape)
	if level.crates > 0:
		for p in game.place(level.obstacle, level.crates, level.crate_layers, level.crate_rows.x, level.crate_rows.y):
			if level.obstacle == "time_bomb":
				game.board.get_cell(p).timer = BOMB_TIMER + 2
	if level.cover_count > 0:
		game.cover(level.cover, level.cover_count, level.cover_layers)
	if level.rescue > 0:
		game.place(level.rescue_item, level.rescue, 0, 0, 1)
	var list: Array[MonsterData] = []
	for id: String in level.monsters:
		var m := Campaign.monster_data(id)
		if m:
			list.append(m)
	var active_rules := BattleRules.make_unarmed(battle_rules) if level.unarmed_mode else battle_rules
	return _run_session(game, list, active_rules, level, seed_value)


func _run_session(game: LinkGame, encounters: Array[MonsterData], active_rules: BattleRules, level: LevelData, seed_value: int) -> Dictionary:
	_rng.seed = seed_value
	_active_level = level
	var queue: Array[MonsterData] = encounters.duplicate()
	var idx := 0
	var state := BattleState.new(active_rules, queue[0])
	state.rng.seed = seed_value
	if level and level.hero_hp > 0:
		state.hero_hp = level.hero_hp
	var progress := LevelProgress.new(level) if level else null
	var stats := {
		"outcome": BattleState.Outcome.ONGOING, "moves": 0, "hero_hp": 0, "gold": 0,
		"rounds": 0, "auto_moves": 0, "max_chain": 0, "damage": 0, "auto_damage": 0.0,
		"first_hit": 0, "specials_made": 0, "specials_fired": 0, "reshuffles": 0,
		"link_squares": 0, "auto_squares": 0, "skills": 0, "first_skill": -1,
	}
	var total_moves := 0
	while state.outcome == BattleState.Outcome.ONGOING and total_moves < MAX_MOVES:
		var used_slot := 1 if wants_skill(state, 1) else (2 if wants_skill(state, 2) else 0)
		if used_slot > 0:
			if stats["skills"] == 0:
				stats["first_skill"] = total_moves
			stats["skills"] += 1
			var skill_report := state.use_skill(used_slot)
			stats["damage"] += skill_report.damage
			if state.outcome == BattleState.Outcome.WON:
				var adv := _advance_encounter(state, queue, idx, progress, level)
				if adv >= 0:
					idx = adv
					continue
			if progress:
				_judge_progress(state, progress, level)
			continue
		var path := choose(game, state)
		if path.is_empty():
			break
		var result := game.play(path)
		var report := state.apply_move(result)
		_apply_board_aftermath(game, state, result, report)
		total_moves += 1
		_count(stats, result, report)
		if progress:
			progress.record(result)
			if state.outcome == BattleState.Outcome.WON and not level.kill:
				state.monster_hp = maxi(state.monster_hp, 1)
				state.outcome = BattleState.Outcome.ONGOING
		if state.outcome == BattleState.Outcome.WON:
			var adv := _advance_encounter(state, queue, idx, progress, level)
			if adv >= 0:
				idx = adv
				continue
		if progress:
			_judge_progress(state, progress, level)
	stats["outcome"] = state.outcome
	stats["moves"] = total_moves
	stats["hero_hp"] = state.hero_hp
	stats["gold"] = state.gold
	_active_level = null
	return stats


func _advance_encounter(state: BattleState, queue: Array[MonsterData], idx: int, progress: LevelProgress, level: LevelData) -> int:
	var splits := state.split_monsters()
	var next_m: MonsterData = null
	var next_idx := idx
	if state.monster.next_phase:
		next_m = load("res://data/monsters/%s.tres" % state.monster.next_phase)
	elif not splits.is_empty():
		for i in splits.size():
			queue.insert(idx + 1 + i, splits[i])
		next_idx = idx + 1
		next_m = queue[next_idx]
	elif idx < queue.size() - 1:
		next_idx = idx + 1
		next_m = queue[next_idx]
	if next_m == null:
		return -1
	if progress and not level.kill and progress.out_of_turns():
		return -1
	var hp := state.hero_hp
	var gold := state.gold
	var rage := state.rage
	var tempo := state.tempo
	var rules := state.rules
	state.monster = next_m
	state.monster_hp = next_m.max_hp
	state.shield = next_m.shield_layers * rules.shield_layer_size
	state.raging = false
	state.delayed = false
	state.grounded_turns = 0
	state.attacks_made = 0
	state.tempo = tempo
	state.countdown = state.attack_every()
	state.hero_hp = hp
	state.gold = gold
	state.rage = rage
	state.rules = rules
	state.outcome = BattleState.Outcome.ONGOING
	return next_idx


func _judge_progress(state: BattleState, progress: LevelProgress, level: LevelData) -> void:
	var down := state.outcome == BattleState.Outcome.WON
	if state.outcome != BattleState.Outcome.LOST and progress.goals_met(down):
		state.outcome = BattleState.Outcome.WON
	elif state.outcome == BattleState.Outcome.ONGOING and progress.out_of_turns():
		state.outcome = BattleState.Outcome.LOST


func _apply_board_aftermath(game: LinkGame, state: BattleState, result: MoveResult, report: TurnReport) -> void:
	var mud_hit := false
	for step in result.steps:
		for b in step.broken:
			mud_hit = mud_hit or b["kind"] == "mud"
	var events := game.end_turn(mud_hit)
	var board_dmg: int = events["bombs"].size() * BOMB_DAMAGE + events["toads"] * TOAD_SPIT + int(events.get("fire_damage", 0))
	if board_dmg > 0 and state.outcome == BattleState.Outcome.ONGOING:
		state.hero_hp = maxi(state.hero_hp - board_dmg, 0)
		if state.hero_hp == 0:
			state.outcome = BattleState.Outcome.LOST
	if state.outcome != BattleState.Outcome.ONGOING or not report.board_spell:
		return
	var power := state.monster.special_power
	match report.board_spell:
		"toads", "burp":
			game.place("poison_toad", power, 1)
		"bomb":
			var placed := game.place("time_bomb", 1, 1)
			for p in placed:
				game.board.get_cell(p).timer = BOMB_TIMER
		"potion":
			game.place("potion_bottle", 1, 1)
		"web", "ice", "marks":
			game.cover("mark" if report.board_spell == "marks" else report.board_spell, power)
		"thorns":
			game.cover("thorn", power)
		"fire":
			game.cover("fire", power, 2)
		"lock_color":
			game.lock_color(-1, 1)
		"steal_special":
			game.steal_special(power)


## Whether to use the hero skill now. Hồi Quang waits until it can heal in full; anything else
## goes as soon as the bar is full, like a player pressing the glowing button.
func wants_skill(state: BattleState, slot := 1) -> bool:
	if not state.skill_ready(slot):
		return false
	if state.skill_for_slot(slot) == "second_wind":
		return state.rules.hero_max_hp - state.hero_hp >= state.rules.second_wind_heal
	return true


## The link this bot plays next, or an empty path if it can't find one.
func choose(game: LinkGame, state: BattleState) -> Array[Vector2i]:
	if strategy == Strategy.RANDOM:
		return _random_link(game)
	_budget = SEARCH_BUDGET
	var best: Array[Vector2i] = []
	var best_score := -INF
	# Start from every square in random order, so ties don't always favor the top-left.
	var starts: Array[Vector2i] = []
	for y in game.board.rows:
		for x in game.board.columns:
			var p := Vector2i(x, y)
			if game.can_extend([], p):
				starts.append(p)
	_shuffle(starts)
	for start in starts:
		var path: Array[Vector2i] = [start]
		var found := _search(game, state, path)
		if found["score"] > best_score:
			best_score = found["score"]
			best = found["path"]
		if _budget <= 0:
			break
	return best


## How much this bot wants to play `path`.
func score(game: LinkGame, state: BattleState, path: Array[Vector2i]) -> float:
	if strategy == Strategy.LONGEST:
		return path.size()
	var color := Resolver.link_color(game.board, path)
	var weight := 0.3
	match color:
		Cell.BlockColor.PURPLE:
			weight = 1.6 if (state.shield > 0 and (_active_level == null or _active_level.kill)) else 0.3
		Cell.BlockColor.RED:
			weight = (1.5 if state.shield == 0 else 0.9) if (_active_level == null or _active_level.kill) else 0.4
		Cell.BlockColor.GREEN:
			weight = 1.4 if state.hero_health() < 0.5 else 0.3
		Cell.NO_COLOR:
			weight = 1.0
	var item_cols := {}
	if _active_level and _active_level.rescue > 0:
		for y in game.board.rows:
			for x in game.board.columns:
				var it := game.board.get_cell(Vector2i(x, y))
				if it and it.is_item():
					item_cols[x] = mini(int(item_cols.get(x, game.board.rows)), y)
	var specials := 0
	var bonus := 0.0
	var touched := {}
	for p in path:
		var c := game.board.get_cell(p)
		if c.is_special():
			specials += 1
		if c.fire > 0:
			bonus += 2.4 if (_active_level and _active_level.cover == "fire") else 1.6
		if c.thorn:
			bonus -= 1.2 if state.hero_health() < 0.7 else 0.4
		if _active_level and _active_level.cover == "footprint" and c.footprint:
			bonus += 5.0
		if item_cols.has(p.x) and p.y > int(item_cols[p.x]):
			bonus += 3.5 if p.y == int(item_cols[p.x]) + 1 else 2.2
		for d in Resolver.NEIGHBORS:
			var q: Vector2i = p + d
			if touched.has(q):
				continue
			touched[q] = true
			var other := game.board.get_cell(q)
			if other and (other.thorn or (other.is_blocker() and not other.is_item())):
				if _active_level and ((_active_level.break_crates and other.blocker == _active_level.obstacle) or (_active_level.break_cover and other.thorn)):
					bonus += 1.8
				else:
					bonus += 0.5
	return path.size() * weight + specials * 3.0 + bonus


## Depth-first over the links starting with `path`; returns the best { "path", "score" }.
func _search(game: LinkGame, state: BattleState, path: Array[Vector2i]) -> Dictionary:
	var best := {"path": [] as Array[Vector2i], "score": -INF}
	if path.size() >= game.rules.min_link:
		best = {"path": path.duplicate(), "score": score(game, state, path)}
	if path.size() >= MAX_LINK:
		return best
	for d in Resolver.NEIGHBORS:
		if _budget <= 0:
			break
		var next: Vector2i = path[-1] + d
		if not game.can_extend(path, next):
			continue
		_budget -= 1
		path.append(next)
		var found := _search(game, state, path)
		path.pop_back()
		if found["score"] > best["score"]:
			best = found
	return best


## A random walk from a random valid square, stopping at a random length of min_link or more.
func _random_link(game: LinkGame) -> Array[Vector2i]:
	var valid_starts: Array[Vector2i] = []
	for y in game.board.rows:
		for x in game.board.columns:
			var p := Vector2i(x, y)
			if game.can_extend([], p):
				valid_starts.append(p)
	if valid_starts.is_empty():
		return []
	for attempt in 200:
		var path: Array[Vector2i] = [valid_starts[_rng.randi_range(0, valid_starts.size() - 1)]]
		while path.size() < MAX_LINK:
			if path.size() >= game.rules.min_link and _rng.randf() < 0.4:
				break
			var options: Array[Vector2i] = []
			for d in Resolver.NEIGHBORS:
				if game.can_extend(path, path[-1] + d):
					options.append(path[-1] + d)
			if options.is_empty():
				break
			path.append(options[_rng.randi_range(0, options.size() - 1)])
		if path.size() >= game.rules.min_link:
			return path
	return []


func _count(stats: Dictionary, result: MoveResult, report: TurnReport) -> void:
	stats["rounds"] += result.chain_length()
	stats["max_chain"] = maxi(stats["max_chain"], result.chain_length())
	if result.chain_length() >= 2:
		stats["auto_moves"] += 1
	if result.reshuffled:
		stats["reshuffles"] += 1
	stats["damage"] += report.damage
	if stats["moves"] == 0:
		stats["first_hit"] = report.damage
	stats["moves"] += 1
	# Red damage before the shield factor, split into the link's round and the rounds after.
	var red_link := 0.0
	var red_auto := 0.0
	for step in result.steps:
		var red: float = step.count_by_color().get(Cell.BlockColor.RED, 0) * battle_rules.red_damage * (1.0 + battle_rules.chain_step * (step.chain - 1))
		if step.chain == 1:
			red_link += red
			stats["link_squares"] += step.cleared.size()
		else:
			red_auto += red
			stats["auto_squares"] += step.cleared.size()
		stats["specials_made"] += step.spawned.size()
		stats["specials_fired"] += step.triggered.size()
	if red_link + red_auto > 0.0:
		stats["auto_damage"] += report.damage * red_auto / (red_link + red_auto)


func _shuffle(items: Array) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = items[i]
		items[i] = items[j]
		items[j] = tmp
