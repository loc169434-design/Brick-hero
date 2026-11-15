class_name BoardModel
extends RefCounted
## The grid of squares. (0, 0) is the top-left corner and y grows downward.

var columns: int
var rows: int
var shape := ""
var _cells: Array = []


func _init(p_columns: int, p_rows: int) -> void:
	columns = p_columns
	rows = p_rows
	_cells.resize(columns * rows)


func is_inside(p: Vector2i) -> bool:
	return p.x >= 0 and p.x < columns and p.y >= 0 and p.y < rows


func is_hole(p: Vector2i) -> bool:
	var cell := get_cell(p)
	return cell != null and cell.is_hole()


## Applies an irregular board shape ("pyramid", "u", "twin_islands", or "" for full rectangle)
## by marking hole squares as Cell.hole() and clearing previous holes.
func apply_shape(p_shape: String) -> void:
	shape = p_shape
	for y in rows:
		for x in columns:
			var p := Vector2i(x, y)
			if is_hole(p):
				set_cell(p, null)
			if _is_shape_hole(p_shape, p):
				set_cell(p, Cell.hole())


func _is_shape_hole(p_shape: String, p: Vector2i) -> bool:
	match p_shape:
		"pyramid":
			if p.y == 0:
				return p.x <= 1 or p.x >= columns - 2
			if p.y == 1:
				return p.x == 0 or p.x == columns - 1
		"u":
			return p.y <= 2 and p.x >= 2 and p.x <= columns - 3
		"twin_islands":
			return p.x == columns / 2
	return false


func get_cell(p: Vector2i) -> Cell:
	return _cells[p.y * columns + p.x] if is_inside(p) else null


func set_cell(p: Vector2i, cell: Cell) -> void:
	_cells[p.y * columns + p.x] = cell


func count() -> int:
	return _cells.size() - _cells.count(null)


## Fills the bottom rows from text, for tests and debug setups.
## R G Y P are colors, * is a star, . is empty; 1 2 3 are crates of that many layers, K a rock
## (2 layers), F an orc flag to rescue; spaces are ignored.
func fill_from_pattern(lines: Array) -> void:
	var top := rows - lines.size()
	for i in lines.size():
		var line: String = lines[i].replace(" ", "")
		for x in mini(line.length(), columns):
			set_cell(Vector2i(x, top + i), _cell_from_char(line[x]))


static func _cell_from_char(ch: String) -> Cell:
	match ch:
		"R":
			return Cell.new(Cell.BlockColor.RED)
		"G":
			return Cell.new(Cell.BlockColor.GREEN)
		"Y":
			return Cell.new(Cell.BlockColor.YELLOW)
		"P":
			return Cell.new(Cell.BlockColor.PURPLE)
		"*":
			return Cell.rainbow()
		"1", "2", "3":
			return Cell.obstacle("crate", int(ch))
		"K":
			return Cell.obstacle("rock", 2)
		"F":
			return Cell.obstacle("orc_flag")
		"#":
			return Cell.hole()
	return null
