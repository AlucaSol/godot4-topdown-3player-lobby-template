class_name PlayerInfo
extends Resource

@export var player_id: int = 0
@export var peer_id: int = 0
@export var player_name: String = "Astronaut"
@export var ready: bool = false
@export var accepted: bool = false
@export var connected: bool = false
@export var is_host: bool = false
@export var is_local: bool = false
@export var is_remote: bool = false
@export var local_input_index: int = -1
@export var controller_id: int = -1
@export var keyboard_assigned: bool = false
@export var active: bool = false


func duplicate_info() -> PlayerInfo:
	var copy := PlayerInfo.new()
	copy.player_id = player_id
	copy.peer_id = peer_id
	copy.player_name = player_name
	copy.ready = ready
	copy.accepted = accepted
	copy.connected = connected
	copy.is_host = is_host
	copy.is_local = is_local
	copy.is_remote = is_remote
	copy.local_input_index = local_input_index
	copy.controller_id = controller_id
	copy.keyboard_assigned = keyboard_assigned
	copy.active = active
	return copy


func to_dict() -> Dictionary:
	return {
		"player_id": player_id,
		"peer_id": peer_id,
		"player_name": player_name,
		"ready": ready,
		"accepted": accepted,
		"connected": connected,
		"is_host": is_host,
		"is_local": is_local,
		"is_remote": is_remote,
		"local_input_index": local_input_index,
		"controller_id": controller_id,
		"keyboard_assigned": keyboard_assigned,
		"active": active,
	}


static func from_dict(data: Dictionary) -> PlayerInfo:
	var player := PlayerInfo.new()
	player.player_id = int(data.get("player_id", 0))
	player.peer_id = int(data.get("peer_id", 0))
	player.player_name = str(data.get("player_name", "Astronaut"))
	player.ready = bool(data.get("ready", false))
	player.accepted = bool(data.get("accepted", false))
	player.connected = bool(data.get("connected", false))
	player.is_host = bool(data.get("is_host", false))
	player.is_local = bool(data.get("is_local", false))
	player.is_remote = bool(data.get("is_remote", false))
	player.local_input_index = int(data.get("local_input_index", -1))
	player.controller_id = int(data.get("controller_id", -1))
	player.keyboard_assigned = bool(data.get("keyboard_assigned", false))
	player.active = bool(data.get("active", false))
	return player
