extends SceneTree
## Plays many fights per monster with each BattleSim strategy and prints a table of how they went:
##   godot --headless --path . -s res://tests/sim_balance.gd -- --fights=300
## Any BattleRules or BoardRules property can be tried without editing data/balance.tres:
##   ... -- --chain_step=0.5 --min_line=4
## and so can the monsters' MonsterData, prefixed with "monster.": --monster.max_hp=60
## Other options: --monster=orc_shield (one monster only), --strategy=2 (one strategy only),
## --seed=1000 (first fight's seed; fight i uses seed + i).

const MONSTERS := ["res://data/monsters/scarecrow.tres", "res://data/monsters/orc_shield.tres"]
const BALANCE := "res://data/balance.tres"


func _initialize() -> void:
	var options := _parse_args()
	var battle_rules: BattleRules = load(BALANCE).duplicate()
	var board_rules := BoardRules.new()
	for key: String in options:
		if key in ["fights", "monster", "strategy", "seed", "campaign", "from"] or key.begins_with("monster."):
			continue
		var target: Resource = battle_rules if key in battle_rules else board_rules if key in board_rules else null
		if target == null:
			print("Không có luật nào tên '%s'" % key)
			quit(1)
			return
		target.set(key, type_convert(options[key], typeof(target.get(key))))
		print("Thử %s = %s" % [key, target.get(key)])

	var fights := int(options.get("fights", "200"))
	var first_seed := int(options.get("seed", "1000"))
	var started := Time.get_ticks_msec()
	if options.has("campaign"):
		var max_lvl := int(options.get("campaign", "58"))
		var from_lvl := int(options.get("from", "1"))
		var strat_filter := int(options.get("strategy", "-1"))
		_run_campaign(max_lvl, from_lvl, fights, first_seed, battle_rules, board_rules, strat_filter)
		print("\n(%.1f giây)" % ((Time.get_ticks_msec() - started) / 1000.0))
		quit()
		return
	for path: String in MONSTERS:
		var monster: MonsterData = load(path).duplicate()
		if options.has("monster") and options["monster"] != monster.id:
			continue
		for key: String in options:
			if key.begins_with("monster."):
				var property := key.trim_prefix("monster.")
				monster.set(property, type_convert(options[key], typeof(monster.get(property))))
		print("\n## %s (máu %d, khiên %d lớp, đánh %d mỗi %d lượt), %d trận mỗi kiểu chơi\n" % [monster.display_name, monster.max_hp, monster.shield_layers, monster.attack, monster.countdown, fights])
		print("| Kiểu chơi | Thắng | Lượt (p10 / giữa / p90) | Máu còn | Thắng trong 3 lượt | Đòn đầu | Lượt có tự nổ | Sát thương từ tự nổ | Vòng / lượt | Dài nhất | Ô đặc biệt sinh / kích | Xáo bảng | Chiêu / trận | Có chiêu | Lượt chiêu đầu |")
		print("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
		for strategy in BattleSim.Strategy.values():
			if options.has("strategy") and int(options["strategy"]) != strategy:
				continue
			var sim := BattleSim.new(board_rules, battle_rules, strategy)
			var runs: Array[Dictionary] = []
			for i in fights:
				runs.append(sim.play_fight(monster, first_seed + i))
			print(_row(BattleSim.STRATEGY_NAMES[strategy], runs))
	print("\n(%.1f giây)" % ((Time.get_ticks_msec() - started) / 1000.0))
	quit()


func _row(name: String, runs: Array[Dictionary]) -> String:
	var wins := runs.filter(func(r: Dictionary) -> bool: return r["outcome"] == BattleState.Outcome.WON)
	var moves: Array = wins.map(func(r: Dictionary) -> int: return r["moves"])
	moves.sort()
	var all_moves := _sum(runs, "moves")
	var firsts: Array = runs.map(func(r: Dictionary) -> int: return r["first_skill"]).filter(func(m: int) -> bool: return m >= 0)
	firsts.sort()
	var quick := wins.filter(func(r: Dictionary) -> bool: return r["moves"] <= 3).size()
	return "| %s | %d%% | %s | %s | %d%% | %.1f | %d%% | %d%% | %.2f | %d | %.1f / %.1f | %.2f | %.1f | %d%% | %s |" % [
		name,
		roundi(100.0 * wins.size() / runs.size()),
		"%d / %d / %d" % [_pick(moves, 0.1), _pick(moves, 0.5), _pick(moves, 0.9)] if moves else "-",
		"%d" % roundi(_sum(wins, "hero_hp") / wins.size()) if wins else "-",
		roundi(100.0 * quick / runs.size()),
		_sum(runs, "first_hit") / runs.size(),
		roundi(100.0 * _sum(runs, "auto_moves") / all_moves),
		roundi(100.0 * _sum(runs, "auto_damage") / maxf(_sum(runs, "damage"), 1.0)),
		_sum(runs, "rounds") / all_moves,
		runs.map(func(r: Dictionary) -> int: return r["max_chain"]).max(),
		_sum(runs, "specials_made") / runs.size(),
		_sum(runs, "specials_fired") / runs.size(),
		_sum(runs, "reshuffles") / runs.size(),
		_sum(runs, "skills") / runs.size(),
		roundi(100.0 * firsts.size() / runs.size()),
		str(_pick(firsts, 0.5)) if firsts else "-",
	]


static func _sum(runs: Array, key: String) -> float:
	var total := 0.0
	for r: Dictionary in runs:
		total += r[key]
	return total


static func _pick(sorted: Array, fraction: float) -> int:
	return sorted[clampi(floori(fraction * sorted.size()), 0, sorted.size() - 1)]


static func _parse_args() -> Dictionary:
	var options := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.substr(2).split("=", true, 1)
			options[parts[0]] = parts[1]
	return options


func _run_campaign(max_lvl: int, from_lvl: int, fights: int, first_seed: int, base_rules: BattleRules, board_rules: BoardRules, strat_filter: int) -> void:
	var camp := Campaign.new()
	print("\n## Chiến dịch màn %d–%d (%d trận mỗi kiểu chơi)\n" % [from_lvl, max_lvl, fights])
	print("| Màn | Quái | Kiểu | Đồ / Chiêu | SMART% | RAND% | Lượt S | Máu S | Vàng TB |")
	print("|---|---|---|---|---|---|---|---|---|")
	var shop_order := ["leather", "iron", "royal", "obsidian", "frost", "sword_plus_1", "sword_plus_2", "sword_plus_3"]
	for n in range(1, max_lvl + 1):
		var lvl := Campaign.level(str(n))
		if lvl == null:
			continue
		if not camp.gear_lost:
			var bought := true
			while bought:
				bought = false
				for item_id: String in shop_order:
					if Gear.offer(item_id, camp.owned, camp.cleared, camp.gold) == Gear.Offer.BUY:
						camp.buy(item_id)
						bought = true
		var rules: BattleRules = Gear.apply_for_level(base_rules, camp.owned, camp.look, lvl)
		rules.yellow_gold *= lvl.gold_multiplier
		if not lvl.unarmed_mode:
			var first_mon := Campaign.monster_data(lvl.monsters[0]) if not lvl.monsters.is_empty() else null
			var want_skill := _best_skill(camp, first_mon)
			rules.skill = want_skill
			camp.skill = want_skill
			if camp.has_skill_2_slot() and camp.skill_2.is_empty():
				camp.pick_skill_2("second_wind")
			rules.skill_2 = camp.skill_2
		var lvl_fights := fights if n >= from_lvl else mini(fights, 8)
		var strats: Array[int] = []
		if n < from_lvl:
			strats.append(BattleSim.Strategy.SMART)
		elif strat_filter >= 0:
			strats.append(strat_filter)
		else:
			strats.append(BattleSim.Strategy.SMART)
			strats.append(BattleSim.Strategy.RANDOM)
		var by_strat := {}
		for s: int in strats:
			var sim := BattleSim.new(board_rules, rules, s as BattleSim.Strategy)
			var runs: Array[Dictionary] = []
			for i in lvl_fights:
				runs.append(sim.play_level(lvl, first_seed + n * 1000 + i))
			by_strat[s] = runs
		var smart_runs: Array = by_strat.get(BattleSim.Strategy.SMART, [])
		var rand_runs: Array = by_strat.get(BattleSim.Strategy.RANDOM, [])
		var smart_wins := smart_runs.filter(func(r: Dictionary) -> bool: return r["outcome"] == BattleState.Outcome.WON)
		var rand_wins := rand_runs.filter(func(r: Dictionary) -> bool: return r["outcome"] == BattleState.Outcome.WON)
		var avg_gold: int = roundi(_sum(smart_wins, "gold") / maxf(smart_wins.size(), 1.0)) if not smart_runs.is_empty() else 12
		if n >= from_lvl:
			var hp_losses := smart_runs.filter(func(r: Dictionary) -> bool: return r["outcome"] == BattleState.Outcome.LOST and int(r["hero_hp"]) == 0).size()
			var turn_losses := smart_runs.size() - smart_wins.size() - hp_losses
			var tag := "BOSS" if lvl.boss else ("HARD" if lvl.hard else ("BONUS" if lvl.bonus else ("UNARM" if lvl.unarmed_mode else ("GOAL" if not lvl.kill else "NORM"))))
			var gear_label := "unarmed" if lvl.unarmed_mode else "%s/%s" % [Gear.best(camp.owned, "outfit"), rules.skill]
			var s_pct := "%d%%" % roundi(100.0 * smart_wins.size() / smart_runs.size()) if not smart_runs.is_empty() else "-"
			var r_pct := "%d%%" % roundi(100.0 * rand_wins.size() / rand_runs.size()) if not rand_runs.is_empty() else "-"
			var moves_arr: Array = smart_wins.map(func(r: Dictionary) -> int: return int(r["moves"]))
			moves_arr.sort()
			var med_m := str(_pick(moves_arr, 0.5)) if not moves_arr.is_empty() else "-"
			var avg_hp := str(roundi(_sum(smart_wins, "hero_hp") / smart_wins.size())) if not smart_wins.is_empty() else "-"
			var loss_note := " (hp0=%d,t=%d)" % [hp_losses, turn_losses] if (hp_losses + turn_losses) > 0 else ""
			print("| %d | %s | %s | %s | %s%s | %s | %s | %s | %d (+%d) |" % [
				n, ",".join(lvl.monsters), tag, gear_label, s_pct, loss_note, r_pct, med_m, avg_hp, avg_gold, camp.gold
			])
		camp.finish_fight(str(n), true, camp.gold + maxi(avg_gold, 8), 3)


static func _best_skill(camp: Campaign, first_mon: MonsterData) -> String:
	if first_mon and first_mon.flying and Gear.skill_unlocked("root_bind", camp.cleared):
		return "root_bind"
	var outfit_sk := Gear.outfit_skill(camp.worn())
	if not outfit_sk.is_empty() and Gear.best(camp.owned, "outfit") == "royal":
		return outfit_sk
	for cand in ["shield_charge", "thunder_slash", "armor_breaker"]:
		if Gear.skill_unlocked(cand, camp.cleared) or cand == Gear.outfit_skill(camp.worn()):
			return cand
	return Gear.STARTING_SKILL
