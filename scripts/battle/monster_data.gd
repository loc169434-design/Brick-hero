class_name MonsterData
extends Resource
## One kind of monster. Each lives in data/monsters/<id>.tres.

## Also names its art folder: assets/characters/<id>/.
@export var id := ""
@export var display_name := ""
@export var max_hp := 80
@export var shield_layers := 0
## False for training dummies: no countdown, never hits back.
@export var counterattacks := true
## Damage to the hero when the countdown runs out.
@export var attack := 10
## Moves between attacks.
@export var countdown := 4
## Every this many attacks is a critical one (BattleRules.monster_crit_multiplier), announced a
## move ahead. 0: never.
@export var crit_every := 0
## Which tile set the board uses during this fight (assets/tiles/<theme>/).
@export var tile_theme := "training"
## Battle backdrop: assets/bg/<background>.png.
@export var background := ""
## Shown one per move, in order, above the fight. For the tutorial.
@export var hints: PackedStringArray = []
## A boss's next form: when this one's health runs out it turns into that monster
## (data/monsters/<next_phase>.tres) instead of falling.
@export var next_phase := ""
## Split monster id (e.g. gingerbread_guard -> "gingerbread_mini"): spawns `split_count` copies
## in place of this monster when defeated.
@export var split_into := ""
@export var split_count := 2
## True while airborne (root_bind drops flying monsters for 2 turns).
@export var flying := false
## What its attacks do besides the damage: "rock", "drum", "poison", "leech", "toads", "web",
## "ice", "bomb", "marks", "lift", "broom", "potion", "burp", "thorns", "steal_special",
## "lock_color", "fire", "self_heal" (comma-separated for cyclic spells). "" for none.
@export var special := ""
## Below this share of its health the monster flies into a rage (like a berserker): it
## attacks a move sooner and RAGE_POWER harder for the rest of the fight. 0: never.
@export var rage_below := 0.0
## How strong the special is: poison per move for "poison", heal amount for "self_heal", or how
## many obstacles/overlays/steals a spell lays.
@export var special_power := 2
