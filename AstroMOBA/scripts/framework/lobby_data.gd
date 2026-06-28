class_name LobbyData
extends Resource

@export var host_id: int = 0
@export var host_peer_id: int = 0
@export var friend_code: String = ""
@export var direct_ip_address: String = ""
@export var port: int = 7777
@export var transport_mode: String = "local"
@export var match_running: bool = false
@export var match_started: bool = false
@export var lobby_open: bool = false
@export var max_players: int = 3
@export var min_players: int = 1
@export var local_coop_enabled: bool = true
@export var lan_enabled: bool = true
@export var direct_ip_enabled: bool = true

var players: Array[PlayerInfo] = []
var pending_players: Array[PlayerInfo] = []
var chat_messages: Array[Dictionary] = []


func duplicate_data() -> LobbyData:
	var copy := LobbyData.new()
	copy.host_id = host_id
	copy.host_peer_id = host_peer_id
	copy.friend_code = friend_code
	copy.direct_ip_address = direct_ip_address
	copy.port = port
	copy.transport_mode = transport_mode
	copy.match_running = match_running
	copy.match_started = match_started
	copy.lobby_open = lobby_open
	copy.max_players = max_players
	copy.min_players = min_players
	copy.local_coop_enabled = local_coop_enabled
	copy.lan_enabled = lan_enabled
	copy.direct_ip_enabled = direct_ip_enabled
	copy.players = _duplicate_player_array(players)
	copy.pending_players = _duplicate_player_array(pending_players)
	copy.chat_messages = _duplicate_dictionary_array(chat_messages)
	return copy


func get_active_accepted_players() -> Array[PlayerInfo]:
	var accepted_players: Array[PlayerInfo] = []
	for player in players:
		if player.accepted and player.active and player.connected:
			accepted_players.append(player.duplicate_info())
	accepted_players.sort_custom(func(a: PlayerInfo, b: PlayerInfo) -> bool: return a.player_id < b.player_id)
	return accepted_players


func to_dict() -> Dictionary:
	return {
		"host_id": host_id,
		"host_peer_id": host_peer_id,
		"friend_code": friend_code,
		"direct_ip_address": direct_ip_address,
		"port": port,
		"transport_mode": transport_mode,
		"match_running": match_running,
		"match_started": match_started,
		"lobby_open": lobby_open,
		"max_players": max_players,
		"min_players": min_players,
		"local_coop_enabled": local_coop_enabled,
		"lan_enabled": lan_enabled,
		"direct_ip_enabled": direct_ip_enabled,
		"players": _player_array_to_dicts(players),
		"pending_players": _player_array_to_dicts(pending_players),
		"chat_messages": _duplicate_dictionary_array(chat_messages),
	}


static func from_dict(data: Dictionary) -> LobbyData:
	var lobby := LobbyData.new()
	lobby.host_id = int(data.get("host_id", 0))
	lobby.host_peer_id = int(data.get("host_peer_id", 0))
	lobby.friend_code = str(data.get("friend_code", ""))
	lobby.direct_ip_address = str(data.get("direct_ip_address", ""))
	lobby.port = int(data.get("port", 7777))
	lobby.transport_mode = str(data.get("transport_mode", "local"))
	lobby.match_running = bool(data.get("match_running", false))
	lobby.match_started = bool(data.get("match_started", false))
	lobby.lobby_open = bool(data.get("lobby_open", false))
	lobby.max_players = int(data.get("max_players", 3))
	lobby.min_players = int(data.get("min_players", 1))
	lobby.local_coop_enabled = bool(data.get("local_coop_enabled", true))
	lobby.lan_enabled = bool(data.get("lan_enabled", true))
	lobby.direct_ip_enabled = bool(data.get("direct_ip_enabled", true))

	for player_data in data.get("players", []):
		if player_data is Dictionary:
			lobby.players.append(PlayerInfo.from_dict(player_data))

	for player_data in data.get("pending_players", []):
		if player_data is Dictionary:
			lobby.pending_players.append(PlayerInfo.from_dict(player_data))

	for message_data in data.get("chat_messages", []):
		if message_data is Dictionary:
			lobby.chat_messages.append(message_data.duplicate(true))

	return lobby


static func _duplicate_player_array(source: Array[PlayerInfo]) -> Array[PlayerInfo]:
	var copy: Array[PlayerInfo] = []
	for player in source:
		copy.append(player.duplicate_info())
	return copy


static func _player_array_to_dicts(source: Array[PlayerInfo]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for player in source:
		result.append(player.to_dict())
	return result


static func _duplicate_dictionary_array(source: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in source:
		result.append(item.duplicate(true))
	return result
