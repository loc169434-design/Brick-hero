class_name Game
extends Node
## The whole game: the world map, and a fight scene laid over it while a fight is on.
## Loads the saved journey at start and saves it after every fight.

const BATTLE_SCENE := "res://scenes/main.tscn"

## Where progress is kept. Tests point it elsewhere.
@export var save_path := Campaign.SAVE_FILE

var campaign: Campaign
var map: MapView
var forge: ForgeView
var battle: Node
var manager: BattleManager

var _fighting := ""


func _ready() -> void:
	var shell := MobileShell.ensure(self)
	shell.register_save_callback(&"campaign", _save_campaign)
	shell.push_back_handler(&"map_quit", func() -> bool:
		shell.open_quit_confirm()
		return true, MobileShell.PRIORITY_MAP)
	campaign = Campaign.from_map()
	campaign.load_progress(save_path)
	map = MapView.new()
	add_child(map)
	map.stop_chosen.connect(show_card)
	map.forge_requested.connect(open_forge)
	map.show_campaign(campaign)
	Bgm.play(&"map")


func _save_campaign() -> void:
	if campaign:
		campaign.save(save_path)


## The level card for stop `id`: who's there, what to do, the stars so far, and a button to fight.
func show_card(id: String) -> void:
	var level := Campaign.level(id)
	if level == null or battle or has_node("Card"):
		return
	var card := LevelCard.new()
	card.name = "Card"
	add_child(card)
	card.show_level(id, level, campaign.stars_at(id))
	var shell := MobileShell.instance()
	if shell:
		shell.push_back_handler(&"level_card", func() -> bool:
			if is_instance_valid(card):
				card.queue_free()
				return true
			return false, MobileShell.PRIORITY_SCREEN)
		card.tree_exited.connect(func() -> void:
			var active := MobileShell.instance()
			if active:
				active.pop_back_handler(&"level_card"))
	card.play.connect(func(level_id: String) -> void:
		card.queue_free()
		start_fight(level_id))


## Plays level `id` (its number).
func start_fight(id: String) -> void:
	var level := Campaign.level(id)
	if level == null or battle:
		return
	_fighting = id
	battle = load(BATTLE_SCENE).instantiate()
	manager = battle.get_node("BattleManager")
	var encounters: Array[MonsterData] = []
	for monster_id in level.monsters:
		encounters.append(Campaign.monster_data(monster_id))
	manager.encounters = encounters
	manager.level = level
	manager.rules = Gear.apply_for_level(manager.rules, campaign.owned, campaign.look, level)
	manager.rules.skill = "" if level.unarmed_mode else campaign.skill
	manager.rules.skill_2 = "" if level.unarmed_mode else campaign.skill_2
	manager.rules.outfit = {"outfit": "unarmed"} if level.unarmed_mode else campaign.battle_outfit()
	manager.rules.yellow_gold *= level.gold_multiplier
	manager.return_to_map = true
	manager.starting_gold = campaign.gold
	# The bag is shared: what the fight uses is gone, and saved at once.
	manager.boosters = campaign.boosters
	manager.booster_used.connect(func(_id: String) -> void: _save_campaign())
	manager.pause_requested.connect(_open_battle_pause)
	manager.fight_over.connect(end_fight)
	map.hide()
	add_child(battle)
	# The map's camera may be scrolled up the map: the fight is seen through its own.
	(battle.get_node("Feel") as Camera2D).make_current()
	var shell := MobileShell.instance()
	if shell:
		shell.push_back_handler(&"battle_back", _on_battle_back, MobileShell.PRIORITY_SCREEN)
	Bgm.play(&"battle")


func open_forge() -> void:
	if forge or battle:
		return
	forge = ForgeView.new()
	add_child(forge)
	forge.closed.connect(close_forge)
	forge.bought.connect(func(_id: String) -> void: _save_campaign())
	forge.dressed.connect(func(_id: String) -> void: _save_campaign())
	forge.skill_picked.connect(func(_id: String) -> void: _save_campaign())
	forge.second_skill_picked.connect(func(_id: String) -> void: _save_campaign())
	map.hide()
	forge.show_campaign(campaign)
	var shell := MobileShell.instance()
	if shell:
		shell.push_back_handler(&"forge_back", _on_forge_back, MobileShell.PRIORITY_SCREEN)


func _on_forge_back() -> bool:
	if forge == null:
		return false
	if not forge._forging.is_empty():
		return true
	var shell := MobileShell.instance()
	if shell:
		shell.open_leave_confirm("Rời lò rèn?", "Quay về bản đồ chiến dịch?", close_forge)
	else:
		close_forge()
	return true


func close_forge() -> void:
	if forge == null:
		return
	var shell := MobileShell.instance()
	if shell:
		shell.pop_back_handler(&"forge_back")
	_save_campaign()
	forge.queue_free()
	forge = null
	map.show()
	map.show_campaign(campaign)


## Leaves the fight for the map. A fight left before it was won counts as lost.
func end_fight(won: bool, gold: int) -> void:
	if battle == null:
		return
	var tree := get_tree()
	if tree and tree.paused:
		tree.paused = false
	var shell := MobileShell.instance()
	if shell:
		shell.pop_back_handler(&"battle_back")
	var was_gear_lost := campaign.gear_lost
	var stars := manager.progress.stars(manager.state.hero_health(), gold - campaign.gold) if won else 0
	var won_at := campaign.index_of(_fighting) if won else -1
	var first_clear := campaign.finish_fight(_fighting, won, gold, stars)
	var level := Campaign.level(_fighting)
	var recovered_gear := first_clear and won and ((was_gear_lost and not campaign.gear_lost) or (level != null and level.recovers_gear))
	var max_stop := int(campaign.stops[-1]["level"]) if not campaign.stops.is_empty() else 58
	var completed_campaign := first_clear and won and (campaign.next_index() < 0 or _fighting == "58" or _fighting == str(max_stop))
	var prize := ""
	if won and level:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		prize = Boosters.reward(first_clear, level.boss or level.hard, stars, rng)
		if prize and not campaign.add_booster(prize):
			prize = ""
	_save_campaign()
	battle.queue_free()
	battle = null
	manager = null
	_fighting = ""
	var chapter := level.chapter if level else 0
	if first_clear and StoryView.has_chapter(chapter):
		await read_story(chapter)
	map.show()
	map.show_campaign(campaign, won_at, first_clear)
	Bgm.play(&"map")
	if recovered_gear and prize:
		map.show_toast("Đã tìm lại trang bị! Nhận: %s!" % Boosters.ITEMS[prize]["name"], 3.4)
	elif recovered_gear:
		map.show_toast("Đã tìm lại toàn bộ trang bị!", 3.2)
	elif prize:
		map.show_toast("Nhận được: %s!" % Boosters.ITEMS[prize]["name"], 3.0)
	if completed_campaign and shell:
		shell.open_coming_soon(max_stop)


## Shows story chapter `number` over everything until it's read or skipped.
func read_story(number: int) -> void:
	var story := StoryView.new()
	add_child(story)
	story.show_chapter(number)
	map.hide()
	var shell := MobileShell.instance()
	if shell:
		shell.push_back_handler(&"story_back", func() -> bool:
			if is_instance_valid(story):
				shell.open_leave_confirm("Bỏ qua cốt truyện?", "Quay về bản đồ ngay bây giờ?", story._finish)
				return true
			return false, MobileShell.PRIORITY_SCREEN)
	await story.finished
	if shell:
		shell.pop_back_handler(&"story_back")
	story.queue_free()


func _on_battle_back() -> bool:
	if battle == null or manager == null:
		return false
	_open_battle_pause()
	return true


func _open_battle_pause() -> void:
	if battle == null or manager == null:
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
			_leave_fight(),
		true
	)


func _leave_fight() -> void:
	if manager == null:
		return
	var won := manager.state.outcome == BattleState.Outcome.WON
	end_fight(won, manager.state.gold)
