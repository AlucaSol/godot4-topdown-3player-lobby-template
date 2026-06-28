class_name ENetTransport
extends TransportBase

var peer: ENetMultiplayerPeer = null
var _is_host: bool = false


func host_session(port: int = 7777, p_max_players: int = 3) -> bool:
	max_players = p_max_players
	_is_host = true
	peer = ENetMultiplayerPeer.new()
	var max_clients: int = max(1, max_players - 1)
	var result: Error = peer.create_server(port, max_clients)
	if result != OK:
		connection_status = "failed: %s" % error_string(result)
		peer = null
		_is_host = false
		return false

	_owner.multiplayer.multiplayer_peer = peer
	connection_status = "connected"
	return true


func join_session(address: String = "", port: int = 7777) -> bool:
	_is_host = false
	peer = ENetMultiplayerPeer.new()
	var target_address := address.strip_edges()
	if target_address.to_lower() == "localhost":
		target_address = "127.0.0.1"
	if target_address.is_empty():
		target_address = "127.0.0.1"

	var result: Error = peer.create_client(target_address, port)
	if result != OK:
		connection_status = "failed: %s" % error_string(result)
		peer = null
		return false

	_owner.multiplayer.multiplayer_peer = peer
	connection_status = "connecting"
	return true


func close() -> void:
	if peer != null:
		peer.close()
	peer = null
	_is_host = false
	connection_status = "disconnected"
	if _owner != null:
		_owner.multiplayer.multiplayer_peer = null


func is_host() -> bool:
	return _is_host


func get_local_peer_id() -> int:
	if _owner == null:
		return 0
	return _owner.multiplayer.get_unique_id()


func get_connected_peer_ids() -> Array[int]:
	if _owner == null:
		return []
	var peers: PackedInt32Array = _owner.multiplayer.get_peers()
	var connected: Array[int] = [get_local_peer_id()]
	for peer_id in peers:
		connected.append(int(peer_id))
	return connected
