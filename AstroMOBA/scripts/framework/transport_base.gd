class_name TransportBase
extends RefCounted

const MODE_LOCAL := "local"
const MODE_LAN := "lan"
const MODE_DIRECT_IP := "direct_ip"

var mode: String = MODE_LOCAL
var connection_status: String = "disconnected"
var max_players: int = 3

var _owner: Node = null


func setup(owner: Node, transport_mode: String) -> void:
	_owner = owner
	mode = transport_mode


func host_session(_port: int = 7777, p_max_players: int = 3) -> bool:
	max_players = p_max_players
	return false


func join_session(_address: String = "", _port: int = 7777) -> bool:
	return false


func close() -> void:
	connection_status = "disconnected"


func is_host() -> bool:
	return false


func get_local_peer_id() -> int:
	return 1


func get_connected_peer_ids() -> Array[int]:
	return [get_local_peer_id()]


func get_connection_status() -> String:
	return connection_status
