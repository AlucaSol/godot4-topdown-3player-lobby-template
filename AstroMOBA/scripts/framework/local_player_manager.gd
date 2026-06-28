extends Node

signal local_player_added(player)
signal local_player_removed(player)
signal input_assigned(player_id, input_index)
signal controller_assigned(player_id, controller_id)
signal controller_unassigned(controller_id)

signal local_join_requested(input_index, controller_id)
signal local_remove_requested(player_id)

var local_players: Array[PlayerInfo] = []
var max_local_players: int = 3
var assigned_controllers: Array[int] = []
var keyboard_player_id: int = 0


func _ready() -> void:
	var lobby := get_node_or_null("/root/LobbyManager")
	if lobby != null:
		lobby.local_player_slot_created.connect(_on_lobby_local_player_slot_created)
		lobby.local_player_slot_removed.connect(_on_lobby_local_player_slot_removed)


func add_local_player() -> bool:
	if not can_add_local_player():
		return false
	local_join_requested.emit(_next_input_index(), -1)
	return true


func remove_local_player(player_id) -> void:
	local_remove_requested.emit(int(player_id))


func reset_local_players() -> void:
	local_players.clear()
	assigned_controllers.clear()
	keyboard_player_id = 0


func assign_keyboard_to_player(player_id) -> bool:
	var player := _find_local_player(int(player_id))
	if player == null:
		return false
	if keyboard_player_id != 0 and keyboard_player_id != player.player_id:
		var previous := _find_local_player(keyboard_player_id)
		if previous != null:
			previous.keyboard_assigned = false
	keyboard_player_id = player.player_id
	player.keyboard_assigned = true
	input_assigned.emit(player.player_id, player.local_input_index)
	return true


func assign_controller_to_player(player_id, controller_id) -> bool:
	var player := _find_local_player(int(player_id))
	var controller := int(controller_id)
	if player == null or is_controller_assigned(controller):
		return false
	player.controller_id = controller
	if not assigned_controllers.has(controller):
		assigned_controllers.append(controller)
	controller_assigned.emit(player.player_id, controller)
	return true


func unassign_controller(controller_id) -> void:
	var controller := int(controller_id)
	for player in local_players:
		if player.controller_id == controller:
			player.controller_id = -1
			break
	assigned_controllers.erase(controller)
	controller_unassigned.emit(controller)


func get_local_players() -> Array[PlayerInfo]:
	return _duplicate_players(local_players)


func get_player_input_index(player_id) -> int:
	var player := _find_local_player(int(player_id))
	return player.local_input_index if player != null else -1


func get_player_controller_id(player_id) -> int:
	var player := _find_local_player(int(player_id))
	return player.controller_id if player != null else -1


func is_controller_assigned(controller_id) -> bool:
	return assigned_controllers.has(int(controller_id))


func can_add_local_player() -> bool:
	return local_players.size() < max_local_players


func _on_lobby_local_player_slot_created(player: PlayerInfo) -> void:
	if _find_local_player(player.player_id) != null:
		return
	if local_players.size() >= max_local_players:
		return
	var local_player := player.duplicate_info()
	local_players.append(local_player)
	if local_player.keyboard_assigned:
		keyboard_player_id = local_player.player_id
	if local_player.controller_id >= 0 and not assigned_controllers.has(local_player.controller_id):
		assigned_controllers.append(local_player.controller_id)
	local_player_added.emit(local_player.duplicate_info())
	input_assigned.emit(local_player.player_id, local_player.local_input_index)
	if local_player.controller_id >= 0:
		controller_assigned.emit(local_player.player_id, local_player.controller_id)


func _on_lobby_local_player_slot_removed(player_id: int) -> void:
	var player := _find_local_player(player_id)
	if player == null:
		return
	local_players.erase(player)
	if keyboard_player_id == player.player_id:
		keyboard_player_id = 0
	if player.controller_id >= 0:
		assigned_controllers.erase(player.controller_id)
		controller_unassigned.emit(player.controller_id)
	local_player_removed.emit(player.duplicate_info())


func _find_local_player(player_id: int) -> PlayerInfo:
	for player in local_players:
		if player.player_id == player_id:
			return player
	return null


func _next_input_index() -> int:
	var used := {}
	for player in local_players:
		used[player.local_input_index] = true
	for index in range(max_local_players):
		if not used.has(index):
			return index
	return local_players.size()


func _duplicate_players(source: Array[PlayerInfo]) -> Array[PlayerInfo]:
	var copy: Array[PlayerInfo] = []
	for player in source:
		copy.append(player.duplicate_info())
	return copy
