class_name LocalTransport
extends TransportBase

var _connected_peer_ids: Array[int] = [1]


func host_session(_port: int = 7777, p_max_players: int = 3) -> bool:
	max_players = p_max_players
	connection_status = "connected"
	_connected_peer_ids = [1]
	return true


func join_session(_address: String = "", _port: int = 7777) -> bool:
	connection_status = "connected"
	_connected_peer_ids = [1]
	return true


func close() -> void:
	connection_status = "disconnected"
	_connected_peer_ids = []


func is_host() -> bool:
	return connection_status == "connected"


func get_local_peer_id() -> int:
	return 1


func get_connected_peer_ids() -> Array[int]:
	return _connected_peer_ids.duplicate()
