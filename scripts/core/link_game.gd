class_name LinkGame
extends RefCounted
## One board in play. It is always full; a move is a link of rules.min_link or more same-colored
## squares, each beside the last (no diagonals). Stars join any color.

var rules: BoardRules
var board: BoardModel

var _rng := RandomNumberGenerator.new()


## A negative seed picks a random one. `p_shape` sets an irregular board silhouette ("pyramid",
## "u", "twin_islands", or "" for rectangular).
func _init(p_rules: BoardRules = null, seed_value: int = -1, p_shape := "") -> void:
	rules = p_rules if p_rules else BoardRules.new()
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	board = BoardModel.new(rules.columns, rules.rows)
	if p_shape:
		board.apply_shape(p_shape)
	deal()


func set_shape(p_shape: String) -> void:
	board.apply_shape(p_shape)
	deal()


## Fills the board with no ready-made lines and at least one possible link. Crates, rocks,
## holes and items stay where they are; only the tiles around them are dealt again. With
## `keep_specials` (the shuffle booster) the player's specials stay too.
func deal(keep_specials := false) -> void:
	for attempt in 200:
		for y in board.rows:
			for x in board.columns:
				var p := Vector2i(x, y)
				var cell := board.get_cell(p)
				if cell and (cell.is_hole() or (keep_specials and cell.is_special())):
					continue
				if cell == null or not (cell.is_blocker() or cell.web or cell.ice > 0 or cell.marked or cell.thorn or cell.fire > 0 or cell.locked_color != Cell.NO_COLOR or cell.footprint):
					board.set_cell(p, Cell.new(_color_without_line(p)))
		if has_move():
			return


## The hammer booster comes down on `p`. Not a move: nothing is linked. Null if there's
## nothing there to hit.
func smash(p: Vector2i) -> MoveResult:
	var cell := board.get_cell(p)
	if cell == null or cell.is_hole():
		return null
	var result := MoveResult.new()
	var squares: Array[Vector2i] = [p]
	result.steps = Resolver.resolve_blast(board, rules, squares, _random_cell)
	if result.steps.is_empty():
		# An item on its way down: the hammer has nothing to break.
		return null
	if not has_move():
		deal()
		result.reshuffled = true
	return result


## The opening-bomb booster: a bomb and a lightning on plain tiles away from the edges, each
## keeping its tile's color. Returns where they went.
func place_opening_specials() -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	for y in range(1, board.rows - 1):
		for x in range(1, board.columns - 1):
			var cell := board.get_cell(Vector2i(x, y))
			if cell and _is_plain_tile(cell):
				spots.append(Vector2i(x, y))
	var placed: Array[Vector2i] = []
	for kind in [Cell.Special.BOMB, Cell.Special.LIGHTNING]:
		if spots.is_empty():
			break
		var p: Vector2i = spots.pop_at(_rng.randi_range(0, spots.size() - 1))
		board.get_cell(p).special = kind
		placed.append(p)
	return placed


func _is_plain_tile(cell: Cell) -> bool:
	return not cell.is_blocker() and not cell.is_special() and not cell.web and cell.ice == 0 and not cell.marked and not cell.thorn and cell.fire == 0 and cell.locked_color == Cell.NO_COLOR and not cell.footprint


## Lays an overlay on `count` random plain tiles between rows `from_row` and `to_row`:
## "ice" (`layers` thick), "web", "mark" (gold tiles only), "thorn", "fire", "locked_color",
## or "footprint". Keeps a link possible. Returns where they went.
func cover(kind: String, count: int, layers := 1, from_row := 0, to_row := -1) -> Array[Vector2i]:
	var last := board.rows - 1 if to_row < 0 else mini(to_row, board.rows - 1)
	var spots: Array[Vector2i] = []
	for y in range(from_row, last + 1):
		for x in board.columns:
			var cell := board.get_cell(Vector2i(x, y))
			if cell == null or not _is_plain_tile(cell):
				continue
			if kind == "mark" and cell.color != Cell.BlockColor.YELLOW:
				continue
			spots.append(Vector2i(x, y))
	var covered: Array[Vector2i] = []
	while covered.size() < count and not spots.is_empty():
		var p: Vector2i = spots.pop_at(_rng.randi_range(0, spots.size() - 1))
		var cell := board.get_cell(p)
		match kind:
			"ice":
				cell.ice = layers
			"web":
				cell.web = true
				if not has_move():
					cell.web = false
					continue
			"mark":
				cell.marked = true
			"thorn":
				cell.thorn = true
			"fire":
				cell.fire = maxi(layers, 2)
			"footprint":
				cell.footprint = true
			"locked_color", "color_lock":
				cell.locked_color = cell.color
				cell.lock_turns = 0
				if not has_move():
					cell.locked_color = Cell.NO_COLOR
					continue
		covered.append(p)
	return covered


## Locks one entire color for `turns` moves while ensuring another color still has a valid link.
## Returns the locked coordinates.
func lock_color(color := -1, turns := 1) -> Array[Vector2i]:
	var colors: Array[int] = []
	if color >= 0 and color < Cell.COLOR_COUNT:
		colors.append(color)
	else:
		for c in Cell.COLOR_COUNT:
			colors.append(c)
		# Shuffle candidates deterministically using _rng.
		for i in range(colors.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var tmp := colors[i]
			colors[i] = colors[j]
			colors[j] = tmp
	for candidate in colors:
		var changed: Array[Vector2i] = []
		for y in board.rows:
			for x in board.columns:
				var p := Vector2i(x, y)
				var cell := board.get_cell(p)
				if cell and not cell.is_blocker() and not cell.is_special() and cell.color == candidate and cell.locked_color == Cell.NO_COLOR:
					cell.locked_color = candidate
					cell.lock_turns = turns
					changed.append(p)
		if not changed.is_empty() and has_move():
			return changed
		for p in changed:
			var cell := board.get_cell(p)
			cell.locked_color = Cell.NO_COLOR
			cell.lock_turns = 0
	return []


## Steals up to `count` player specials off the board and turns them back into plain tiles.
func steal_special(count := 1) -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	for y in board.rows:
		for x in board.columns:
			var p := Vector2i(x, y)
			var cell := board.get_cell(p)
			if cell and not cell.is_blocker() and cell.is_special():
				spots.append(p)
	var stolen: Array[Vector2i] = []
	while stolen.size() < count and not spots.is_empty():
		var p: Vector2i = spots.pop_at(_rng.randi_range(0, spots.size() - 1))
		var old := board.get_cell(p)
		var color := old.color if old.color != Cell.NO_COLOR else _color_without_line(p)
		board.set_cell(p, Cell.new(color))
		stolen.append(p)
	if not stolen.is_empty() and not has_move():
		deal()
	return stolen


## Counts the cells for which `test` is true.
func count(test: Callable) -> int:
	var total := 0
	for y in board.rows:
		for x in board.columns:
			var cell := board.get_cell(Vector2i(x, y))
			if cell and test.call(cell):
				total += 1
	return total


## What the board does on its own once a move has played out, before the monster's turn:
## time bombs and potion bottles tick down and go off at zero (they leave the board), mud
## that wasn't hit this move creeps onto a tile beside it, timed color locks tick down,
## fire burns 1 HP/tile and spreads every 2 turns, and thorns grow 1 adjacent cell per turn.
## Returns {"bombs": [Vector2i…], "potions": [Vector2i…], "mud": Vector2i or null, "toads": int,
##          "fire_damage": int, "fires": [Vector2i…], "thorn": Vector2i or null}.
func end_turn(mud_hit: bool, _turn_info := {}) -> Dictionary:
	var events := {"bombs": [], "potions": [], "mud": null, "toads": 0, "fire_damage": 0, "fires": [], "thorn": null}
	var muds: Array[Vector2i] = []
	var fire_sources: Array[Vector2i] = []
	var fire_count := 0
	var thorns: Array[Vector2i] = []
	for y in board.rows:
		for x in board.columns:
			var p := Vector2i(x, y)
			var cell := board.get_cell(p)
			if cell == null or cell.is_hole():
				continue
			if cell.locked_color != Cell.NO_COLOR and cell.lock_turns > 0:
				cell.lock_turns -= 1
				if cell.lock_turns <= 0:
					cell.locked_color = Cell.NO_COLOR
					cell.lock_turns = 0
			if cell.fire > 0:
				fire_count += 1
				events["fire_damage"] += 1
				cell.fire -= 1
				if cell.fire <= 0:
					cell.fire = 2
					fire_sources.append(p)
			if cell.thorn:
				thorns.append(p)
			if not cell.is_blocker():
				continue
			match cell.blocker:
				"time_bomb", "potion_bottle":
					cell.timer -= 1
					if cell.timer <= 0:
						events["bombs" if cell.blocker == "time_bomb" else "potions"].append(p)
						board.set_cell(p, Cell.new(_rng.randi_range(0, Cell.COLOR_COUNT - 1)))
				"mud":
					muds.append(p)
				"poison_toad":
					events["toads"] += 1
	if not mud_hit and not muds.is_empty():
		muds.shuffle()
		for p in muds:
			var spots: Array[Vector2i] = []
			for d in Resolver.NEIGHBORS:
				var q: Vector2i = p + d
				var cell := board.get_cell(q)
				if cell and _is_plain_tile(cell):
					spots.append(q)
			if not spots.is_empty():
				var q: Vector2i = spots[_rng.randi_range(0, spots.size() - 1)]
				board.set_cell(q, Cell.obstacle("mud", 1))
				if has_move():
					events["mud"] = q
					break
				board.set_cell(q, Cell.new(_rng.randi_range(0, Cell.COLOR_COUNT - 1)))
	if not fire_sources.is_empty() and fire_count < 6:
		while not fire_sources.is_empty():
			var p: Vector2i = fire_sources.pop_at(_rng.randi_range(0, fire_sources.size() - 1))
			var spots: Array[Vector2i] = []
			for d in Resolver.NEIGHBORS:
				var q: Vector2i = p + d
				var cell := board.get_cell(q)
				if cell and _is_plain_tile(cell):
					spots.append(q)
			if not spots.is_empty():
				var q: Vector2i = spots[_rng.randi_range(0, spots.size() - 1)]
				board.get_cell(q).fire = 2
				events["fires"].append(q)
				break
	if not thorns.is_empty() and thorns.size() < 24:
		thorns.shuffle()
		for p in thorns:
			var spots: Array[Vector2i] = []
			for d in Resolver.NEIGHBORS:
				var q: Vector2i = p + d
				var cell := board.get_cell(q)
				if cell and _is_plain_tile(cell):
					spots.append(q)
			if not spots.is_empty():
				var q: Vector2i = spots[_rng.randi_range(0, spots.size() - 1)]
				board.get_cell(q).thorn = true
				events["thorn"] = q
				break
	if not has_move():
		deal()
	return events


## Puts `count` obstacles of `kind` (`layers` thick; 0 for items) on random tiles between rows
## `from_row` and `to_row`, keeping at least one link possible. Returns where they went.
func place(kind: String, count: int, layers := 0, from_row := 0, to_row := -1) -> Array[Vector2i]:
	var last := board.rows - 1 if to_row < 0 else mini(to_row, board.rows - 1)
	var spots: Array[Vector2i] = []
	for y in range(from_row, last + 1):
		for x in board.columns:
			var cell := board.get_cell(Vector2i(x, y))
			if cell and _is_plain_tile(cell):
				spots.append(Vector2i(x, y))
	var placed: Array[Vector2i] = []
	while placed.size() < count and not spots.is_empty():
		var p: Vector2i = spots.pop_at(_rng.randi_range(0, spots.size() - 1))
		var before := board.get_cell(p)
		board.set_cell(p, Cell.obstacle(kind, layers))
		if has_move():
			placed.append(p)
		else:
			board.set_cell(p, before)
	return placed


## Whether `p` can be added to the end of `path` (or start it, if `path` is empty).
func can_extend(path: Array[Vector2i], p: Vector2i) -> bool:
	var cell := board.get_cell(p)
	if cell == null or cell.is_blocker() or cell.web or cell.is_locked() or path.has(p):
		return false
	if path.is_empty():
		return true
	var step := p - path[-1]
	if absi(step.x) + absi(step.y) != 1:
		return false
	var color := Resolver.link_color(board, path)
	return color == Cell.NO_COLOR or cell.matches(color)


func is_valid(path: Array[Vector2i]) -> bool:
	if path.size() < rules.min_link:
		return false
	var traced: Array[Vector2i] = []
	for p in path:
		if not can_extend(traced, p):
			return false
		traced.append(p)
	return true


## Plays `path`. Returns null and changes nothing if it isn't a valid link.
func play(path: Array[Vector2i]) -> MoveResult:
	if not is_valid(path):
		return null
	var result := MoveResult.new()
	result.path = path.duplicate()
	result.steps = Resolver.resolve_link(board, rules, result.path, _random_cell)
	if not has_move():
		deal()
		result.reshuffled = true
	return result


func has_move() -> bool:
	for y in board.rows:
		for x in board.columns:
			var pos := Vector2i(x, y)
			if not can_extend([] as Array[Vector2i], pos):
				continue
			var start: Array[Vector2i] = [pos]
			if _can_grow(start):
				return true
	return false


## Depth-first: can `path` be extended to rules.min_link squares?
func _can_grow(path: Array[Vector2i]) -> bool:
	if path.size() >= rules.min_link:
		return true
	for d in Resolver.NEIGHBORS:
		var next: Vector2i = path[-1] + d
		if can_extend(path, next):
			path.append(next)
			var found := _can_grow(path)
			path.pop_back()
			if found:
				return true
	return false


## A new square dropping in. Now and then a red one is a critical tile.
func _random_cell() -> Cell:
	var cell := Cell.new(_rng.randi_range(0, Cell.COLOR_COUNT - 1))
	if cell.color == Cell.BlockColor.RED and _rng.randf() < rules.crit_tile_chance and critical_tiles() < rules.max_crit_tiles:
		cell.critical = true
	return cell


func critical_tiles() -> int:
	var count := 0
	for y in board.rows:
		for x in board.columns:
			var cell := board.get_cell(Vector2i(x, y))
			if cell and cell.critical:
				count += 1
	return count


## A random color that doesn't complete a line with the squares already dealt to the left or above.
func _color_without_line(p: Vector2i) -> int:
	var banned := {}
	var reach := rules.min_line - 1
	for d in [Vector2i.LEFT, Vector2i.UP]:
		var first := board.get_cell(p + d)
		if first == null:
			continue
		var same := true
		for i in range(2, reach + 1):
			var other := board.get_cell(p + d * i)
			same = same and other != null and other.color == first.color
		if same:
			banned[first.color] = true
	var choices: Array[int] = []
	for c in Cell.COLOR_COUNT:
		if not banned.has(c):
			choices.append(c)
	return choices[_rng.randi_range(0, choices.size() - 1)]
