class_name TestPlayerSpawner
extends Node

signal player_scene_spawned(player_id, node)
signal player_scene_removed(player_id)
signal all_player_scenes_refreshed

@export var player_scene: PackedScene = preload("res://scenes/player.tscn")
@export var spawn_root_path: NodePath = NodePath("../PlayerSpawnRoot")
@export var spawn_points_root_path: NodePath = NodePath("../SpawnPoints")
@export var fallback_spacing: float = 2.5

var _spawned_players: Dictionary = {}


func _ready() -> void:
	var lobby := get_node_or_null("/root/LobbyManager")
	if lobby != null:
		lobby.lobby_updated.connect(_on_lobby_updated)
		lobby.returned_to_main_menu.connect(clear_all)

	var match_manager := get_node_or_null("/root/MatchManager")
	if match_manager != null:
		match_manager.match_started.connect(_on_match_visibility_changed)
		match_manager.match_ended.connect(_on_match_visibility_changed)

	refresh_player_scenes()


func refresh_player_scenes(lobby_data: LobbyData = null) -> void:
	if not is_inside_tree():
		return

	var data := lobby_data
	var lobby := get_node_or_null("/root/LobbyManager")
	if data == null and lobby != null:
		data = lobby.get_lobby_data()

	var active_players: Array[PlayerInfo] = []
	if data != null:
		active_players = data.get_active_accepted_players()

	var desired_ids := {}
	for index in range(active_players.size()):
		var player := active_players[index]
		desired_ids[player.player_id] = true
		if not _spawned_players.has(player.player_id):
			_spawn_player(player, index)
		else:
			_update_player_node(player, index)

	for player_id in _spawned_players.keys().duplicate():
		if not desired_ids.has(player_id):
			_remove_spawned_player(player_id)

	all_player_scenes_refreshed.emit()


func clear_all() -> void:
	if not is_inside_tree():
		return

	for player_id in _spawned_players.keys().duplicate():
		_remove_spawned_player(player_id)
	all_player_scenes_refreshed.emit()


func _on_lobby_updated(lobby_data: LobbyData) -> void:
	if not is_inside_tree():
		return
	refresh_player_scenes(lobby_data)


func _on_match_visibility_changed() -> void:
	if not is_inside_tree():
		return
	refresh_player_scenes()


func _spawn_player(player: PlayerInfo, spawn_index: int) -> void:
	if player_scene == null:
		return
	var spawn_root := _get_spawn_root()
	var node := player_scene.instantiate()
	node.name = "Player_%d" % player.player_id
	node.set_meta("player_id", player.player_id)
	spawn_root.add_child(node)
	if node is Node3D:
		node.global_position = _get_spawn_position(spawn_index)
	_spawned_players[player.player_id] = node
	_update_player_node(player, spawn_index)
	player_scene_spawned.emit(player.player_id, node)


func _update_player_node(player: PlayerInfo, spawn_index: int) -> void:
	var node: Node = _spawned_players.get(player.player_id)
	if node == null:
		return
	node.name = "Player_%d" % player.player_id
	if node.has_method("set_player_info"):
		node.set_player_info(player.duplicate_info())


func _remove_spawned_player(player_id: int) -> void:
	var node: Node = _spawned_players.get(player_id)
	_spawned_players.erase(player_id)
	if node != null and is_instance_valid(node):
		node.queue_free()
	player_scene_removed.emit(player_id)


func _get_spawn_root() -> Node:
	var root := get_node_or_null(spawn_root_path)
	if root != null:
		return root
	return get_parent()


func _get_spawn_position(spawn_index: int) -> Vector3:
	var spawn_points := get_node_or_null(spawn_points_root_path)
	if spawn_points != null and spawn_index < spawn_points.get_child_count():
		var marker := spawn_points.get_child(spawn_index)
		if marker is Node3D:
			return marker.global_position
	var x := float(spawn_index - 1) * fallback_spacing
	return Vector3(x, 1.0, 0.0)
