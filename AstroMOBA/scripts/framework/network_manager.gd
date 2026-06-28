extends Node

signal connected
signal disconnected
signal connection_failed(reason)
signal peer_connected(peer_id)
signal peer_disconnected(peer_id)
signal host_changed
signal transport_mode_changed(mode)
signal message_received(method_name, args, sender_peer_id)
signal server_started
signal server_stopped

const DEFAULT_PORT := 7777
const DEFAULT_MAX_PLAYERS := 3
const JOIN_TIMEOUT_SECONDS := 8.0
const MODE_LOCAL := "local"
const MODE_LAN := "lan"
const MODE_DIRECT_IP := "direct_ip"

var _transport: TransportBase = null
var _transport_mode: String = MODE_LOCAL
var _connection_status: String = "disconnected"
var _connected_peer_ids: Array[int] = []
var _received_messages: Array[Dictionary] = []
var _join_timeout_timer: Timer = null


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_join_timeout_timer = Timer.new()
	_join_timeout_timer.one_shot = true
	_join_timeout_timer.wait_time = JOIN_TIMEOUT_SECONDS
	_join_timeout_timer.timeout.connect(_on_join_timeout)
	add_child(_join_timeout_timer)


func host_session(mode := MODE_LOCAL, port := DEFAULT_PORT, max_players := DEFAULT_MAX_PLAYERS) -> bool:
	_shutdown_current_transport(false)
	set_transport_mode(mode)
	_transport = _create_transport(_transport_mode)
	_transport.setup(self, _transport_mode)

	print("Host session starting on port %d (%s)" % [port, _transport_mode])
	if not _transport.host_session(port, max_players):
		_connection_status = _transport.get_connection_status()
		print("Host session failed: %s" % _connection_status)
		connection_failed.emit(_connection_status)
		return false

	_connection_status = _transport.get_connection_status()
	_connected_peer_ids = [_transport.get_local_peer_id()]
	print("Host session started")
	server_started.emit()
	connected.emit()
	return true


func join_session(address := "", port := DEFAULT_PORT, mode := MODE_LOCAL) -> bool:
	_shutdown_current_transport(false)
	set_transport_mode(mode)
	_transport = _create_transport(_transport_mode)
	_transport.setup(self, _transport_mode)

	print("Join requested: %s:%d (%s)" % [address, port, _transport_mode])
	if not _transport.join_session(address, port):
		_connection_status = _transport.get_connection_status()
		print("Join request failed immediately: %s" % _connection_status)
		connection_failed.emit(_connection_status)
		return false

	_connection_status = _transport.get_connection_status()
	if _transport_mode == MODE_LOCAL:
		_connected_peer_ids = [_transport.get_local_peer_id()]
		connected.emit()
	else:
		_start_join_timeout()
	return true


func host_lan_session(port := DEFAULT_PORT, max_players := DEFAULT_MAX_PLAYERS) -> bool:
	return host_session(MODE_LAN, port, max_players)


func join_lan_session(address, port := DEFAULT_PORT) -> bool:
	return join_session(str(address), port, MODE_LAN)


func host_direct_ip_session(port := DEFAULT_PORT, max_players := DEFAULT_MAX_PLAYERS) -> bool:
	return host_session(MODE_DIRECT_IP, port, max_players)


func join_direct_ip_session(address, port := DEFAULT_PORT) -> bool:
	return join_session(str(address), port, MODE_DIRECT_IP)


func disconnect_session() -> void:
	_shutdown_current_transport(true)


func reset_network_state() -> void:
	_shutdown_current_transport(false)
	set_transport_mode(MODE_LOCAL)
	_connection_status = "disconnected"
	_connected_peer_ids.clear()
	_received_messages.clear()
	print("Network state reset")


func send_rpc(target_peer_id, method_name, args := []) -> void:
	var message_args: Array = args if args is Array else [args]
	var peer_id := int(target_peer_id)
	if _transport_mode == MODE_LOCAL or _transport == null:
		_receive_local_message(str(method_name), message_args, get_local_peer_id())
		return

	if peer_id <= 0:
		broadcast_rpc(method_name, message_args)
		return

	rpc_id(peer_id, "_receive_transport_rpc", str(method_name), message_args)


func broadcast_rpc(method_name, args := []) -> void:
	var message_args: Array = args if args is Array else [args]
	if _transport_mode == MODE_LOCAL or _transport == null:
		_receive_local_message(str(method_name), message_args, get_local_peer_id())
		return

	rpc("_receive_transport_rpc", str(method_name), message_args)


func receive_rpc() -> Array[Dictionary]:
	var messages := _received_messages.duplicate(true)
	_received_messages.clear()
	return messages


func get_transport_mode() -> String:
	return _transport_mode


func set_transport_mode(mode) -> void:
	var normalized := _normalize_mode(str(mode))
	if _transport_mode == normalized:
		return
	_transport_mode = normalized
	transport_mode_changed.emit(_transport_mode)


func is_host() -> bool:
	if _transport == null:
		return false
	return _transport.is_host()


func get_local_peer_id() -> int:
	if _transport == null:
		return 1
	return _transport.get_local_peer_id()


func get_connected_peer_ids() -> Array[int]:
	if _transport != null:
		return _transport.get_connected_peer_ids()
	return _connected_peer_ids.duplicate()


func get_connection_status() -> String:
	return _connection_status


@rpc("any_peer", "reliable")
func _receive_transport_rpc(method_name: String, args: Array) -> void:
	var sender_peer_id := multiplayer.get_remote_sender_id()
	if sender_peer_id == 0:
		sender_peer_id = get_local_peer_id()
	_store_and_emit_message(method_name, args, sender_peer_id)


func _receive_local_message(method_name: String, args: Array, sender_peer_id: int) -> void:
	_store_and_emit_message(method_name, args, sender_peer_id)


func _store_and_emit_message(method_name: String, args: Array, sender_peer_id: int) -> void:
	var message := {
		"method_name": method_name,
		"args": args.duplicate(true),
		"sender_peer_id": sender_peer_id,
	}
	_received_messages.append(message)
	message_received.emit(method_name, args, sender_peer_id)


func _create_transport(mode: String) -> TransportBase:
	match _normalize_mode(mode):
		MODE_LAN, MODE_DIRECT_IP:
			return ENetTransport.new()
		_:
			return LocalTransport.new()


func _normalize_mode(mode: String) -> String:
	match mode:
		MODE_LAN:
			return MODE_LAN
		MODE_DIRECT_IP:
			return MODE_DIRECT_IP
		_:
			return MODE_LOCAL


func _shutdown_current_transport(emit_signal: bool) -> void:
	_stop_join_timeout()
	var was_connected := _connection_status == "connected" or _connection_status == "connecting"
	var was_host := is_host()
	if _transport != null:
		_transport.close()
	_transport = null
	_connection_status = "disconnected"
	_connected_peer_ids.clear()
	_received_messages.clear()
	if emit_signal and was_connected:
		if was_host:
			server_stopped.emit()
		disconnected.emit()


func _on_peer_connected(peer_id: int) -> void:
	if not _connected_peer_ids.has(peer_id):
		_connected_peer_ids.append(peer_id)
	print("Peer connected: %d" % peer_id)
	peer_connected.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	_connected_peer_ids.erase(peer_id)
	print("Peer disconnected: %d" % peer_id)
	peer_disconnected.emit(peer_id)


func _on_connected_to_server() -> void:
	_stop_join_timeout()
	_connection_status = "connected"
	_connected_peer_ids = [get_local_peer_id(), 1]
	print("Client connected to server")
	connected.emit()


func _on_connection_failed() -> void:
	_stop_join_timeout()
	_connection_status = "failed"
	print("Connection failed")
	connection_failed.emit("Connection failed.")


func _on_server_disconnected() -> void:
	_stop_join_timeout()
	_connection_status = "disconnected"
	_connected_peer_ids.clear()
	print("Server disconnected")
	disconnected.emit()


func _start_join_timeout() -> void:
	if _join_timeout_timer == null:
		return
	_join_timeout_timer.start(JOIN_TIMEOUT_SECONDS)


func _stop_join_timeout() -> void:
	if _join_timeout_timer != null and not _join_timeout_timer.is_stopped():
		_join_timeout_timer.stop()


func _on_join_timeout() -> void:
	if _connection_status != "connecting":
		return
	print("Connection timed out")
	_shutdown_current_transport(false)
	_connection_status = "failed"
	connection_failed.emit("Connection timed out.")
