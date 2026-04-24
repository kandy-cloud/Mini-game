extends Node2D

enum GameState {
	REVEAL,
	COLLAPSE,
	PLAY,
	WIN,
	FAIL,
}

const TILE_WALL := 1
const TILE_PATH := 0
const TOUCH_DEADZONE := 28.0

var level_configs := [
	{"maze_size": 5, "reveal_time": 4.0, "complexity": 0.08},
	{"maze_size": 5, "reveal_time": 3.8, "complexity": 0.10},
	{"maze_size": 6, "reveal_time": 3.6, "complexity": 0.12},
	{"maze_size": 6, "reveal_time": 3.3, "complexity": 0.14},
	{"maze_size": 6, "reveal_time": 3.0, "complexity": 0.16},
	{"maze_size": 7, "reveal_time": 2.8, "complexity": 0.18},
	{"maze_size": 7, "reveal_time": 2.6, "complexity": 0.20},
	{"maze_size": 8, "reveal_time": 2.5, "complexity": 0.22},
	{"maze_size": 8, "reveal_time": 2.3, "complexity": 0.24},
	{"maze_size": 9, "reveal_time": 2.0, "complexity": 0.26},
	{"maze_size": 10, "reveal_time": 2.0, "complexity": 0.28},
	{"maze_size": 10, "reveal_time": 1.9, "complexity": 0.30},
	{"maze_size": 11, "reveal_time": 1.8, "complexity": 0.32},
	{"maze_size": 11, "reveal_time": 1.7, "complexity": 0.34},
	{"maze_size": 12, "reveal_time": 1.5, "complexity": 0.36},
	{"maze_size": 12, "reveal_time": 1.5, "complexity": 0.40},
	{"maze_size": 13, "reveal_time": 1.4, "complexity": 0.44},
	{"maze_size": 14, "reveal_time": 1.3, "complexity": 0.48},
	{"maze_size": 14, "reveal_time": 1.2, "complexity": 0.52},
	{"maze_size": 15, "reveal_time": 1.0, "complexity": 0.56},
]

@onready var level_label: Label = $HUD/LevelLabel
@onready var timer_label: Label = $HUD/TimerLabel
@onready var message_label: Label = $HUD/MessageLabel

var rng := RandomNumberGenerator.new()
var state := GameState.REVEAL
var current_level := 0
var maze := []
var maze_cells := Vector2i.ZERO
var grid_width := 0
var grid_height := 0
var tile_size := 32.0
var board_origin := Vector2.ZERO
var player_cell := Vector2i.ONE
var start_cell := Vector2i.ONE
var exit_cell := Vector2i.ONE
var solution_path: Array[Vector2i] = []
var reveal_time := 3.0
var state_elapsed := 0.0
var play_time := 0.0
var maze_visibility := 1.0
var pulse_time := 0.0
var flash_color := Color(0, 0, 0, 0)
var flash_strength := 0.0
var swipe_start := Vector2.ZERO
var has_swipe_start := false

func _ready() -> void:
	rng.randomize()
	set_process(true)
	queue_redraw()
	start_level(current_level)

func start_level(index: int) -> void:
	current_level = index % level_configs.size()
	var config: Dictionary = level_configs[current_level]
	maze_cells = Vector2i(config["maze_size"], config["maze_size"])
	reveal_time = float(config["reveal_time"])
	_generate_level(maze_cells, float(config["complexity"]))
	player_cell = start_cell
	state = GameState.REVEAL
	state_elapsed = 0.0
	play_time = 0.0
	maze_visibility = 1.0
	pulse_time = 0.0
	flash_strength = 0.0
	message_label.text = ""
	level_label.text = "LEVEL %d" % (current_level + 1)
	timer_label.text = "%.1fs" % reveal_time
	queue_redraw()

func _generate_level(size: Vector2i, complexity: float) -> void:
	grid_width = size.x * 2 + 1
	grid_height = size.y * 2 + 1
	maze.resize(grid_height)
	for y in range(grid_height):
		maze[y] = []
		maze[y].resize(grid_width)
		for x in range(grid_width):
			maze[y][x] = TILE_WALL

	var visited := {}
	var stack: Array[Vector2i] = []
	var start_room := Vector2i.ZERO
	stack.append(start_room)
	visited[_cell_key(start_room)] = true
	_set_room_path(start_room)

	while not stack.is_empty():
		var current: Vector2i = stack[-1]
		var neighbors := _unvisited_neighbors(current, size, visited)
		if neighbors.is_empty():
			stack.pop_back()
			continue
		var picked: Dictionary = neighbors[rng.randi_range(0, neighbors.size() - 1)]
		var next_room: Vector2i = picked["cell"]
		var dir: Vector2i = picked["dir"]
		_carve_between(current, next_room, dir)
		visited[_cell_key(next_room)] = true
		stack.append(next_room)

	start_cell = Vector2i(1, 1)
	exit_cell = _find_farthest_path_cell(start_cell)
	solution_path = _find_solution_path(start_cell, exit_cell)
	_add_fake_paths(complexity)
	_fit_board()

func _fit_board() -> void:
	var viewport := get_viewport_rect().size
	var available_size := Vector2(viewport.x - 80.0, viewport.y - 220.0)
	tile_size = floor(min(available_size.x / float(grid_width), available_size.y / float(grid_height)))
	tile_size = max(tile_size, 18.0)
	var board_size := Vector2(grid_width, grid_height) * tile_size
	board_origin = Vector2(
		(viewport.x - board_size.x) * 0.5,
		(viewport.y - board_size.y) * 0.5 + 56.0
	)

func _set_room_path(room: Vector2i) -> void:
	var grid_pos := Vector2i(room.x * 2 + 1, room.y * 2 + 1)
	maze[grid_pos.y][grid_pos.x] = TILE_PATH

func _carve_between(a: Vector2i, b: Vector2i, dir: Vector2i) -> void:
	_set_room_path(a)
	_set_room_path(b)
	var a_grid := Vector2i(a.x * 2 + 1, a.y * 2 + 1)
	var wall_pos := a_grid + dir
	maze[wall_pos.y][wall_pos.x] = TILE_PATH

func _unvisited_neighbors(cell: Vector2i, size: Vector2i, visited: Dictionary) -> Array:
	var dirs := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	var out := []
	for dir in dirs:
		var next := cell + dir
		if next.x < 0 or next.y < 0 or next.x >= size.x or next.y >= size.y:
			continue
		if visited.has(_cell_key(next)):
			continue
		out.append({"cell": next, "dir": dir})
	return out

func _find_farthest_path_cell(from: Vector2i) -> Vector2i:
	var queue: Array[Vector2i] = [from]
	var distances := {_cell_key(from): 0}
	var farthest := from
	while not queue.is_empty():
		var current := queue.pop_front()
		for next in _path_neighbors(current):
			var key := _cell_key(next)
			if distances.has(key):
				continue
			distances[key] = distances[_cell_key(current)] + 1
			queue.append(next)
			if distances[key] > distances[_cell_key(farthest)]:
				farthest = next
	return farthest

func _find_solution_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var queue: Array[Vector2i] = [from]
	var came_from := {_cell_key(from): Vector2i(-1, -1)}
	while not queue.is_empty():
		var current := queue.pop_front()
		if current == to:
			break
		for next in _path_neighbors(current):
			var key := _cell_key(next)
			if came_from.has(key):
				continue
			came_from[key] = current
			queue.append(next)
	var path: Array[Vector2i] = []
	var cursor := to
	while cursor != Vector2i(-1, -1):
		path.push_front(cursor)
		cursor = came_from.get(_cell_key(cursor), Vector2i(-1, -1))
	return path

func _path_neighbors(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var next := cell + dir
		if _is_inside(next) and maze[next.y][next.x] == TILE_PATH:
			out.append(next)
	return out

func _is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_width and cell.y < grid_height

func _add_fake_paths(complexity: float) -> void:
	var attempts := int(round(grid_width * grid_height * complexity))
	for _i in range(attempts):
		var wall := Vector2i(rng.randi_range(1, grid_width - 2), rng.randi_range(1, grid_height - 2))
		if maze[wall.y][wall.x] != TILE_WALL:
			continue
		var horizontal := maze[wall.y][wall.x - 1] == TILE_PATH and maze[wall.y][wall.x + 1] == TILE_WALL
		var vertical := maze[wall.y - 1][wall.x] == TILE_PATH and maze[wall.y + 1][wall.x] == TILE_WALL
		if horizontal and rng.randf() < 0.5:
			maze[wall.y][wall.x] = TILE_PATH
		elif vertical:
			maze[wall.y][wall.x] = TILE_PATH

func _process(delta: float) -> void:
	state_elapsed += delta
	pulse_time = max(pulse_time - delta * 4.0, 0.0)
	flash_strength = max(flash_strength - delta * 2.5, 0.0)

	match state:
		GameState.REVEAL:
			timer_label.text = "%.1fs" % max(reveal_time - state_elapsed, 0.0)
			if state_elapsed >= reveal_time:
				state = GameState.COLLAPSE
				state_elapsed = 0.0
		GameState.COLLAPSE:
			maze_visibility = 1.0 - clamp(state_elapsed / 0.7, 0.0, 1.0)
			timer_label.text = "MEMORIZE"
			if state_elapsed >= 0.7:
				maze_visibility = 0.0
				state = GameState.PLAY
				state_elapsed = 0.0
				timer_label.text = "0.0s"
		GameState.PLAY:
			play_time += delta
			timer_label.text = "%.1fs" % play_time
		GameState.FAIL:
			timer_label.text = "%.1fs" % play_time
			if state_elapsed >= 0.5:
				start_level(current_level)
		GameState.WIN:
			timer_label.text = "%.1fs" % play_time
			if state_elapsed >= 0.7:
				start_level(current_level + 1)

	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var dir := Vector2i.ZERO
		if event.keycode == KEY_UP or event.keycode == KEY_W:
			dir = Vector2i.UP
		elif event.keycode == KEY_DOWN or event.keycode == KEY_S:
			dir = Vector2i.DOWN
		elif event.keycode == KEY_LEFT or event.keycode == KEY_A:
			dir = Vector2i.LEFT
		elif event.keycode == KEY_RIGHT or event.keycode == KEY_D:
			dir = Vector2i.RIGHT
		if dir != Vector2i.ZERO:
			_attempt_move(dir)

	if event is InputEventScreenTouch:
		if event.pressed:
			swipe_start = event.position
			has_swipe_start = true
		else:
			has_swipe_start = false

	if event is InputEventScreenDrag and has_swipe_start:
		var drag_delta := event.position - swipe_start
		if drag_delta.length() < TOUCH_DEADZONE:
			return
		has_swipe_start = false
		if abs(drag_delta.x) > abs(drag_delta.y):
			_attempt_move(Vector2i.RIGHT if drag_delta.x > 0.0 else Vector2i.LEFT)
		else:
			_attempt_move(Vector2i.DOWN if drag_delta.y > 0.0 else Vector2i.UP)

func _attempt_move(dir: Vector2i) -> void:
	if state != GameState.PLAY:
		return
	var target := player_cell + dir
	pulse_time = 1.0
	if not _is_inside(target) or maze[target.y][target.x] == TILE_WALL:
		_trigger_fail()
		return
	player_cell = target
	if player_cell == exit_cell:
		_trigger_win()

func _trigger_fail() -> void:
	state = GameState.FAIL
	state_elapsed = 0.0
	maze_visibility = 0.35
	message_label.text = "WRONG TURN"
	flash_color = Color(1, 0.18, 0.18, 0.55)
	flash_strength = 1.0

func _trigger_win() -> void:
	state = GameState.WIN
	state_elapsed = 0.0
	message_label.text = "ESCAPED"
	flash_color = Color(0.18, 1, 0.45, 0.45)
	flash_strength = 1.0

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color(0.054, 0.062, 0.094), true)
	_draw_maze()
	_draw_solution_hint()
	_draw_exit()
	_draw_player()
	if flash_strength > 0.0:
		draw_rect(
			Rect2(Vector2.ZERO, get_viewport_rect().size),
			Color(flash_color.r, flash_color.g, flash_color.b, flash_color.a * flash_strength),
			true
		)

func _draw_maze() -> void:
	if maze_visibility <= 0.0:
		return
	var wall_color := Color(0.85, 0.87, 0.9, 0.92 * maze_visibility)
	var path_color := Color(0.32, 0.36, 0.45, 0.12 * maze_visibility)
	for y in range(grid_height):
		for x in range(grid_width):
			var rect := Rect2(board_origin + Vector2(x, y) * tile_size, Vector2.ONE * tile_size)
			if maze[y][x] == TILE_WALL:
				draw_rect(rect.grow(-1.0), wall_color, true)
			elif state == GameState.REVEAL:
				draw_rect(rect.grow(-4.0), path_color, true)

func _draw_solution_hint() -> void:
	if state != GameState.FAIL:
		return
	for cell in solution_path:
		var center := _cell_center(cell)
		draw_circle(center, tile_size * 0.16, Color(1.0, 0.86, 0.35, 0.9))

func _draw_exit() -> void:
	var rect := Rect2(_cell_top_left(exit_cell) + Vector2.ONE * tile_size * 0.18, Vector2.ONE * tile_size * 0.64)
	draw_rect(rect.grow(tile_size * 0.14), Color(0.15, 1.0, 0.45, 0.18 + pulse_time * 0.08), true)
	draw_rect(rect, Color(0.25, 1.0, 0.5, 1.0), true)

func _draw_player() -> void:
	var radius := tile_size * (0.24 + pulse_time * 0.04)
	draw_circle(_cell_center(player_cell), radius, Color(0.35, 0.72, 1.0, 1.0))
	if state == GameState.REVEAL:
		draw_circle(_cell_center(start_cell), radius * 1.3, Color(0.35, 0.72, 1.0, 0.18))

func _cell_top_left(cell: Vector2i) -> Vector2:
	return board_origin + Vector2(cell.x, cell.y) * tile_size

func _cell_center(cell: Vector2i) -> Vector2:
	return _cell_top_left(cell) + Vector2.ONE * tile_size * 0.5

func _cell_key(cell: Vector2i) -> String:
	return "%d:%d" % [cell.x, cell.y]
