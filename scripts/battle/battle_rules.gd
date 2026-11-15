class_name BattleRules
extends Resource
## Every number that turns cleared squares into a fight. Edited in data/balance.tres.

@export var hero_max_hp := 100

@export_group("Per cleared square")
## Red: damage to the monster.
@export var red_damage := 2.0
## Green: healing for the hero.
@export var green_heal := 1.0
## Yellow: gold.
@export var yellow_gold := 1.0
## Purple: shield points stripped.
@export var purple_shield := 2.0

@export_group("Multipliers")
## Round n of a chain counts 1 + chain_step × (n - 1) times: x1, x2, x3…
@export var chain_step := 1.0

@export_group("Critical hits")
## Red damage of a critical hit is multiplied by this.
@export var crit_multiplier := 2.0
## Chance of a critical hit on any move that deals red damage, on top of critical tiles.
@export_range(0.0, 1.0) var crit_chance := 0.0
## A monster's critical attack (MonsterData.crit_every) hits this many times harder.
@export var monster_crit_multiplier := 1.5

@export_group("Hero gear")
## Taken off every monster attack by the armour; an attack still does at least 1.
@export var armor := 0
## 0..1: how much of a monster's critical bonus the armour (its helmet) stops. 1 makes critical attacks
## hit like normal ones.
@export_range(0.0, 1.0) var crit_guard := 0.0

@export_group("Shield")
## Shield points per layer.
@export var shield_layer_size := 10
## Red damage dealt while any shield is left is multiplied by this.
@export_range(0.0, 1.0) var shielded_damage_factor := 0.5
## A chain reaching this round smashes one whole layer on top of the purple.
@export var layer_break_chain := 3

@export_group("Rage and hero skill")
## The hero's skills this fight: one of BattleState.SKILLS (and optional 2nd slot after level 58).
@export var skill := "armor_breaker"
@export var skill_2 := ""
## Act 3 unarmed prison mode: no gear bonuses, no rage, no skills; each red square deals 1 damage.
@export var unarmed := false
## HP lost per thorn tile directly linked through in a move.
@export var thorn_damage := 2
## Rage it takes to use the skill; the bar stops filling there.
@export var rage_max := 100
## Rage per plain square cleared (specials don't count), whatever the chain round.
@export var rage_per_square := 2.0
## Extra rage for each fusion of two specials.
@export var rage_per_fusion := 12.0
## At most this much rage from one move.
@export var rage_per_move := 40
## Phá Giáp: strips this many shield points, then hits like this many red squares (so a
## better sword hits harder), halved like red while shield is left.
@export var armor_breaker_shield := 10
@export var armor_breaker_squares := 8.0
## Hồi Quang: health back.
@export var second_wind_heal := 25
## Lôi Trảm: hits like this many red squares (halved by a shield) and holds the monster's
## attack back a move.
@export var thunder_slash_squares := 8.0
## Hộ Thể: the monster's next attack does this much less.
@export var iron_guard_block := 12
## Phong Kiếm: this many spinning cuts, each like this many red squares.
@export var blade_vortex_hits := 3
@export var blade_vortex_squares := 3.0
## Tinh Kiếm: hits like this many red squares straight through any shield, leaving it whole.
@export var starfall_squares := 7.0
## The outfits' own skills (Gear.ITEMS[outfit]["skill"], docs/ideas/outfit_skills.md).
## Lộn Chém (leather): hits like this many red squares and washes out any poison.
@export var tumble_cut_squares := 8.0
## Khiên Phá (iron): smashes this many whole shield layers, hits like this many red squares,
## and holds the monster's attack back a move.
@export var shield_charge_layers := 2
@export var shield_charge_squares := 4.0
## Hiệu Lệnh (royal): health back, and the next moves' red squares hit this much harder.
@export var royal_rally_heal := 10
@export var royal_rally_moves := 3
@export var royal_rally_power := 1.5
## Hắc Trảm (obsidian): hits like this many red squares straight through any shield, and costs
## the hero this much health. It can't be used with that much health or less.
@export var obsidian_cleave_squares := 12.0
@export var obsidian_cleave_cost := 5
## Băng Phong (frost): hits like this many red squares and holds the monster's attack back
## this many moves.
@export var frost_nova_squares := 4.0
@export var frost_nova_moves := 2
## Rễ Trói (Act 3, level 37): holds the monster's attack back `root_bind_moves` turns and drops
## flying monsters to the ground for `root_bind_ground_turns` turns.
@export var root_bind_squares := 4.0
@export var root_bind_moves := 1
@export var root_bind_ground_turns := 2
## What the hero wears, for drawing him (Gear.outfit); set with the gear by Gear.apply.
@export var outfit := {}


## Copy of `base` stripped for the Act 3 unarmed prison arc (levels 43-47).
static func make_unarmed(base: BattleRules) -> BattleRules:
	var copy: BattleRules = base.duplicate()
	copy.unarmed = true
	copy.red_damage = 1.0
	copy.armor = 0
	copy.crit_guard = 0.0
	copy.skill = ""
	copy.skill_2 = ""
	copy.rage_per_square = 0.0
	copy.rage_per_fusion = 0.0
	copy.outfit = {"outfit": "unarmed"}
	return copy
