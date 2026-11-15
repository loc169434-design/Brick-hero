class_name BattleState
extends RefCounted
## One fight, the hero against one monster. Pure rules with no nodes, so tests run headless.
## Each move, the cleared squares act by color and fill the hero's rage, then the monster's
## countdown ticks. A full rage bar lets the hero use a skill between moves.

enum Outcome { ONGOING, WON, LOST }

## The hero skills, by BattleRules.skill, and what their button says.
const SKILLS := {
	"armor_breaker": "PHÁ GIÁP",
	"second_wind": "HỒI QUANG",
	"thunder_slash": "LÔI TRẢM",
	"iron_guard": "HỘ THỂ",
	"blade_vortex": "PHONG KIẾM",
	"starfall_strike": "TINH KIẾM",
	"tumble_cut": "LỘN CHÉM",
	"shield_charge": "KHIÊN PHÁ",
	"royal_rally": "HIỆU LỆNH",
	"obsidian_cleave": "HẮC TRẢM",
	"frost_nova": "BĂNG PHONG",
	"root_bind": "RỄ TRÓI",
}

var rules: BattleRules
var monster: MonsterData
var hero_hp: int
var monster_hp: int
## Shield points; every rules.shield_layer_size points is one layer.
var shield: int
## Moves left until the monster attacks.
var countdown: int
## Moves the war drum has taken off the monster's countdown (MonsterData.special "drum").
var tempo := 0
## Poison eating the hero's health: this much a move, for poison_turns more moves. More poison
## stacks on top and starts the count again; gathering CURE_GREENS green squares in one move
## washes it all out.
var poison := 0
var poison_turns := 0
## Whether the hero is a toad (moves left), cursed by the Toad Witch's bottle: red squares do
## a single point each and the skill bar can't be used.
var toad_turns := 0
## Moves left with the sword turned into a broom: red squares do half damage. A link of
## BROOM_BREAK_LINK squares or more breaks the spell.
var broom_turns := 0
## Hộ Thể: this much comes off the monster's next attack, then it's spent.
var guard := 0
## Lôi Trảm, Khiên Phá or Băng Phong has already held the monster's current attack back.
var delayed := false
## Hiệu Lệnh: moves left with red squares hitting harder (rules.royal_rally_power).
var rally_turns := 0
## Rễ Trói: turns remaining that a flying monster is pulled to the ground.
var grounded_turns := 0
## The monster has flown into a rage (MonsterData.rage_below): faster, harder attacks.
var raging := false
var gold := 0
## Fills from cleared squares; at rules.rage_max the hero skill is ready. Starts empty each fight.
var rage := 0
var outcome := Outcome.ONGOING
## Moves played this fight.
var moves := 0
## Attacks the monster has made this fight, for its critical every crit_every attacks.
var attacks_made := 0
## The hour and the sky the fight is fought under (Weather.HOURS, Weather.SKIES).
var time_of_day := Weather.DEFAULT_HOUR
var weather := Weather.DEFAULT_SKY
## For lucky critical hits. Fixed seed by default so tests and the balance bot repeat;
## the game randomizes it.
var rng := RandomNumberGenerator.new()


func _init(p_rules: BattleRules, p_monster: MonsterData) -> void:
	rules = p_rules
	monster = p_monster
	hero_hp = rules.hero_max_hp
	monster_hp = monster.max_hp
	shield = monster.shield_layers * rules.shield_layer_size
	countdown = monster.countdown
	rng.seed = 0


func shield_layers() -> int:
	return ceili(float(shield) / rules.shield_layer_size)


## Shown above the monster one move ahead, so the player can react.
func attacks_next_move() -> bool:
	return monster.counterattacks and outcome == Outcome.ONGOING and countdown == 1


## Whether the monster's next attack is its critical one. Announced along with the attack.
func next_attack_is_critical() -> bool:
	return monster.counterattacks and monster.crit_every > 0 and (attacks_made + 1) % monster.crit_every == 0


const POISON_TURNS := 3
## A raging monster's attacks hit this many times harder.
const RAGE_POWER := 1.25
const CURE_GREENS := 3
const BROOM_BREAK_LINK := 6


func poison_hero(damage: int) -> void:
	poison += damage
	poison_turns = POISON_TURNS


## A `free` result (the hammer booster) acts like a move's squares but isn't one: the
## monster's countdown and the hero's curses don't tick, and it isn't counted.
func apply_move(result: MoveResult, free := false) -> TurnReport:
	var report := TurnReport.new()
	if outcome != Outcome.ONGOING:
		report.outcome = outcome
		return report
	report.chain = result.chain_length()
	report.link_length = result.path.size()
	if not result.steps.is_empty() and not result.steps[0].clusters.is_empty():
		report.link_color = result.steps[0].clusters[0]["color"]

	var red := 0.0
	var green := 0.0
	var yellow := 0.0
	var purple := 0.0
	var smashes := 0
	var thorn_hits := 0
	var red_power := _effective_red_damage()
	for step in result.steps:
		var mult := 1.0 + rules.chain_step * (step.chain - 1)
		var counts := step.count_by_color()
		red += counts.get(Cell.BlockColor.RED, 0) * red_power * mult
		green += counts.get(Cell.BlockColor.GREEN, 0) * rules.green_heal * mult
		yellow += counts.get(Cell.BlockColor.YELLOW, 0) * rules.yellow_gold * mult
		purple += counts.get(Cell.BlockColor.PURPLE, 0) * rules.purple_shield * mult
		thorn_hits += step.thorn_hits
		if step.chain >= rules.layer_break_chain:
			smashes += 1
		for cell in step.cleared_cells:
			if cell.critical:
				report.critical = true
	if thorn_hits > 0 and not free:
		report.thorn_damage = mini(thorn_hits * rules.thorn_damage, hero_hp)
		hero_hp -= report.thorn_damage
		if hero_hp == 0:
			outcome = Outcome.LOST
	# Under a curse the sword hits softer: a broom sweeps for half, a toad's tongue for 1 a square.
	if broom_turns > 0 and result.path.size() >= BROOM_BREAK_LINK:
		broom_turns = 0
		report.broom_broken = true
	if toad_turns > 0:
		var reds := 0
		for step in result.steps:
			reds += step.count_by_color().get(Cell.BlockColor.RED, 0)
		red = reds
	elif broom_turns > 0:
		red *= 0.5
	if rally_turns > 0 and not free:
		red *= rules.royal_rally_power
		rally_turns -= 1
	if red > 0.0 and not report.critical and rng.randf() < rules.crit_chance:
		report.critical = true
	if report.critical and red > 0.0:
		red *= rules.crit_multiplier
	else:
		report.critical = false

	_strike(red, purple, smashes, report)
	if not raging and monster.rage_below > 0.0 and monster_hp > 0 and monster_health() <= monster.rage_below:
		raging = true
		report.raged = true
		countdown = mini(countdown, attack_every())
	report.heal = mini(roundi(green), rules.hero_max_hp - hero_hp)
	hero_hp += report.heal
	report.gold = roundi(yellow)
	gold += report.gold
	if not free:
		_tick_curses(result, report)

	if monster_hp <= 0:
		outcome = Outcome.WON
	elif outcome == Outcome.LOST:
		pass
	elif monster.counterattacks and not free:
		countdown -= 1
		if countdown <= 0:
			report.monster_critical = next_attack_is_critical()
			report.monster_attack = monster_hit(report.monster_critical)
			if guard > 0:
				report.guarded = mini(guard, report.monster_attack)
				report.monster_attack -= report.guarded
				guard = 0
			delayed = false
			hero_hp = maxi(hero_hp - report.monster_attack, 0)
			attacks_made += 1
			match monster.special:
				"rock":
					report.rock_thrown = true
				"drum":
					tempo += 1
					report.drummed = true
				"poison":
					poison_hero(monster.special_power)
					report.poisoned = true
				"leech":
					report.leeched = mini(report.monster_attack, monster.max_hp - monster_hp)
					monster_hp += report.leeched
				"":
					pass
				_:
					# Self-heal resolves on the monster immediately; board spells wait for BattleManager.
					var spell := _next_spell()
					if spell == "self_heal":
						var heal_amount := maxi(monster.special_power, 8)
						report.monster_healed = mini(monster.max_hp - monster_hp, heal_amount)
						monster_hp += report.monster_healed
					else:
						report.board_spell = spell
			countdown = attack_every()
			if hero_hp == 0:
				outcome = Outcome.LOST
	report.rage_gained = _gain_rage(result)
	report.outcome = outcome
	if not free:
		if grounded_turns > 0:
			grounded_turns -= 1
		moves += 1
	return report


## The potion booster: up to `amount` health back, not a move. Returns the report to play.
func drink_potion(amount: int) -> TurnReport:
	var report := TurnReport.new()
	report.outcome = outcome
	if outcome != Outcome.ONGOING:
		return report
	report.booster = "potion"
	report.heal = mini(amount, rules.hero_max_hp - hero_hp)
	hero_hp += report.heal
	return report


func skill_for_slot(slot := 1) -> String:
	if rules.unarmed:
		return ""
	return rules.skill_2 if slot == 2 else rules.skill


## Whether the hero skill in `slot` (1 or 2) can be used now: full bar, fight on, and effective.
func skill_ready(slot := 1) -> bool:
	var chosen := skill_for_slot(slot)
	if rules.unarmed or outcome != Outcome.ONGOING or rage < rules.rage_max or not SKILLS.has(chosen) or toad_turns > 0:
		return false
	match chosen:
		"second_wind":
			return hero_hp < rules.hero_max_hp
		"iron_guard":
			return guard == 0 and monster.counterattacks
		"obsidian_cleave":
			return hero_hp > rules.obsidian_cleave_cost
	return true


## Spends the full bar on the hero skill in `slot` (1 or 2). Not a move: countdown doesn't tick.
func use_skill(slot := 1) -> TurnReport:
	var report := TurnReport.new()
	report.outcome = outcome
	if not skill_ready(slot):
		return report
	var chosen := skill_for_slot(slot)
	rage = 0
	report.skill = chosen
	var red_power := _effective_red_damage()
	match chosen:
		"armor_breaker":
			_strike(rules.armor_breaker_squares * red_power, rules.armor_breaker_shield, 0, report)
		"second_wind":
			report.heal = mini(rules.second_wind_heal, rules.hero_max_hp - hero_hp)
			hero_hp += report.heal
		"thunder_slash":
			_strike(rules.thunder_slash_squares * red_power, 0, 0, report)
			_hold_back(1, report)
		"iron_guard":
			guard = rules.iron_guard_block
			report.guard = guard
		"blade_vortex":
			report.hits = rules.blade_vortex_hits
			_strike(rules.blade_vortex_hits * rules.blade_vortex_squares * red_power, 0, 0, report)
		"starfall_strike":
			report.damage = mini(roundi(rules.starfall_squares * red_power), monster_hp)
			monster_hp -= report.damage
			report.pierced = true
		"tumble_cut":
			_strike(rules.tumble_cut_squares * red_power, 0, 0, report)
			if poison_turns > 0:
				poison = 0
				poison_turns = 0
				report.cured = true
		"shield_charge":
			_strike(rules.shield_charge_squares * red_power, 0, rules.shield_charge_layers, report)
			_hold_back(1, report)
		"royal_rally":
			report.heal = mini(rules.royal_rally_heal, rules.hero_max_hp - hero_hp)
			hero_hp += report.heal
			rally_turns = rules.royal_rally_moves
			report.rallied = rally_turns
		"obsidian_cleave":
			report.damage = mini(roundi(rules.obsidian_cleave_squares * red_power), monster_hp)
			monster_hp -= report.damage
			report.pierced = true
			report.self_damage = rules.obsidian_cleave_cost
			hero_hp -= report.self_damage
		"frost_nova":
			_strike(rules.frost_nova_squares * red_power, 0, 0, report)
			_hold_back(rules.frost_nova_moves, report)
		"root_bind":
			_strike(rules.root_bind_squares * red_power, 0, 0, report)
			_hold_back(rules.root_bind_moves, report)
			report.rooted = true
			grounded_turns = maxi(grounded_turns, rules.root_bind_ground_turns)
			report.grounded = rules.root_bind_ground_turns
	if monster_hp <= 0:
		outcome = Outcome.WON
	report.outcome = outcome
	return report


func is_grounded() -> bool:
	return not monster.flying or grounded_turns > 0


## Monster parts spawned when this monster splits on death (`split_into`).
func split_monsters() -> Array[MonsterData]:
	var spawns: Array[MonsterData] = []
	if monster.split_into.is_empty():
		return spawns
	var path := "res://data/monsters/%s.tres" % monster.split_into
	if not ResourceLoader.exists(path):
		return spawns
	var child: MonsterData = load(path)
	if child == null:
		return spawns
	for i in maxi(monster.split_count, 1):
		spawns.append(child)
	return spawns


## Holds the monster's coming attack back `moves` moves, once per attack: a second hold before
## it strikes does nothing.
func _hold_back(moves: int, report: TurnReport) -> void:
	if monster.counterattacks and not delayed and monster_hp > 0:
		countdown += moves
		delayed = true
		report.delayed = true
		report.held = moves


## Shield points come off first, then whole layers for each smash, so purple and long chains open
## the way for the red in the same blow. Red is halved while any shield is left.
func _strike(red: float, shield_points: float, smashes: int, report: TurnReport) -> void:
	var shield_before := shield
	var layers_before := shield_layers()
	shield = maxi(shield - roundi(shield_points), 0)
	for i in smashes:
		shield = maxi((shield_layers() - 1) * rules.shield_layer_size, 0)
	report.shield_damage = shield_before - shield
	report.layers_broken = layers_before - shield_layers()
	var damage := red * (rules.shielded_damage_factor if shield > 0 else 1.0)
	report.damage = mini(roundi(damage), monster_hp)
	monster_hp -= report.damage


## Plain squares cleared and fusions set off fill the bar, up to rules.rage_per_move a move.
func _gain_rage(result: MoveResult) -> int:
	if rules.unarmed:
		return 0
	var squares := 0
	var fusions := 0
	for step in result.steps:
		fusions += step.fusions.size()
		for cell in step.cleared_cells:
			if not cell.is_special():
				squares += 1
	var gain := mini(roundi(squares * rules.rage_per_square + fusions * rules.rage_per_fusion), rules.rage_per_move)
	gain = mini(gain, rules.rage_max - rage)
	rage += gain
	return gain


func _effective_red_damage() -> float:
	return 1.0 if rules.unarmed else rules.red_damage


func _effective_armor() -> int:
	return 0 if rules.unarmed else rules.armor


func _effective_crit_guard() -> float:
	return 0.0 if rules.unarmed else rules.crit_guard


## What a monster attack takes off the hero after the armour.
func monster_hit(critical: bool) -> int:
	var crit_bonus := (rules.monster_crit_multiplier - 1.0) * (1.0 - _effective_crit_guard()) if critical else 0.0
	var rage := RAGE_POWER if raging else 1.0
	return maxi(roundi(monster.attack * rage * (1.0 + crit_bonus)) - _effective_armor(), 1)


## Moves between the monster's attacks, sped up by the war drum, but never under 2.
func attack_every() -> int:
	if raging:
		return maxi(monster.countdown - tempo - 1, 1)
	return maxi(monster.countdown - tempo, mini(2, monster.countdown))


## Poison bites and the curses wear off, once per move.
func _tick_curses(result: MoveResult, report: TurnReport) -> void:
	if poison_turns > 0:
		var greens := 0
		for step in result.steps:
			greens += step.count_by_color().get(Cell.BlockColor.GREEN, 0)
		if greens >= CURE_GREENS:
			poison = 0
			poison_turns = 0
			report.cured = true
		else:
			report.poison_damage = mini(poison, hero_hp)
			hero_hp -= report.poison_damage
			poison_turns -= 1
			if poison_turns == 0:
				poison = 0
			if hero_hp == 0:
				outcome = Outcome.LOST
	if toad_turns > 0:
		toad_turns -= 1
		report.toad_back = toad_turns == 0
	if broom_turns > 0:
		broom_turns -= 1
		report.broom_broken = report.broom_broken or broom_turns == 0


## The spell a monster with board spells casts on this attack: its `special` names one, or a
## list of them separated by "," taken in turn.
func _next_spell() -> String:
	var spells := monster.special.split(",")
	return spells[(attacks_made - 1) % spells.size()].strip_edges()


## The spell the monster's next attack will cast, "" for none: shown a move ahead.
func coming_spell() -> String:
	if monster.special in ["", "rock", "drum", "poison", "leech"]:
		return ""
	var spells := monster.special.split(",")
	return spells[attacks_made % spells.size()].strip_edges()


func hero_health() -> float:
	return clampf(float(hero_hp) / rules.hero_max_hp, 0.0, 1.0)


func monster_health() -> float:
	return clampf(float(monster_hp) / monster.max_hp, 0.0, 1.0)


## The board filled up: the fight is lost whatever the health bars say.
func lose() -> void:
	if outcome == Outcome.ONGOING:
		outcome = Outcome.LOST
