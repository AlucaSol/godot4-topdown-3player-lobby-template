extends Node

signal lobby_created(code)
signal lobby_joined(lobby_data)
signal lobby_join_failed(reason)
signal lobby_updated(lobby_data)
signal player_joined(player)
signal player_left(player)
signal local_player_joined(player)
signal local_player_removed(player)
signal remote_player_joined(player)
signal remote_player_left(player)
signal pending_player_joined(player)
signal player_accepted(player)
signal player_declined(player)
signal ready_changed(player)
signal friend_code_changed(code)
signal host_changed(player)
signal returned_to_main_menu
signal lobby_full
signal chat_message_received(sender_id, sender_name, message)
signal all_players_ready_changed(is_ready)
signal accepted_into_match(player_id)

signal match_begin_requested
signal match_end_requested
signal main_menu_return_requested
signal local_player_slot_created(player)
signal local_player_slot_removed(player_id)

const DEFAULT_PORT := 7777
const MODE_LOCAL := "local"
const MODE_LAN := "lan"
const MODE_DIRECT_IP := "direct_ip"
const HOST_PEER_ID := 1
const HOST_MIGRATION_FAILURE_DELAY := 2.5

var host_id: int = 0
var host_peer_id: int = 0
var players: Array[PlayerInfo] = []
var pending_players: Array[PlayerInfo] = []
var chat_messages: Array[Dictionary] = []
var friend_code: String = ""
var direct_ip_address: String = ""
var port: int = DEFAULT_PORT
var transport_mode: String = MODE_LOCAL
var match_running: bool = false
var match_started: bool = false
var lobby_open: bool = false
var max_players: int = 3
var min_players: int = 1
var local_coop_enabled: bool = true
var lan_enabled: bool = true
var direct_ip_enabled: bool = true

var _has_joined_remote_lobby := false
var _pending_join_address := ""
var _pending_join_mode := MODE_LOCAL
var _intentional_disconnect := false
var _last_all_players_ready := false
var _host_migration_failure_in_progress := false


func _ready() -> void:
	var network := get_node_or_null("/root/NetworkManager")
	if network != null:
		network.connected.connect(_on_network_connected)
		network.disconnected.connect(_on_network_disconnected)
		network.peer_disconnected.connect(_on_network_peer_disconnected)
		network.message_received.connect(_on_network_message_received)
		network.connection_failed.connect(_on_network_connection_failed)

	var local_manager := get_node_or_null("/root/LocalPlayerManager")
	if local_manager != null:
		local_manager.local_join_requested.connect(_on_local_join_requested)
		local_manager.local_remove_requested.connect(remove_local_player)


func host_lobby(mode := MODE_LOCAL, p_port := DEFAULT_PORT) -> bool:
	var normalized_mode := _normalize_mode(mode)
	if normalized_mode == MODE_LOCAL and not local_coop_enabled:
		lobby_join_failed.emit("Local co-op is disabled.")
		return false
	if normalized_mode == MODE_LAN and not lan_enabled:
		lobby_join_failed.emit("LAN play is disabled.")
		return false
	if normalized_mode == MODE_DIRECT_IP and not direct_ip_enabled:
		lobby_join_failed.emit("Direct-IP play is disabled.")
		return false

	_intentional_disconnect = false
	_reset_lobby_state()
	var network := _network()
	if network != null and not network.host_session(normalized_mode, p_port, max_players):
		lobby_join_failed.emit("Could not host session.")
		return false

	transport_mode = normalized_mode
	port = p_port
	friend_code = _generate_friend_code()
	direct_ip_address = "0.0.0.0" if normalized_mode != MODE_LOCAL else ""
	lobby_open = true
	host_id = 1
	host_peer_id = _local_peer_id()

	var host_player := _make_player(host_id, host_peer_id, "Player 1", true, true, 0, -1)
	host_player.ready = true
	host_player.keyboard_assigned = true
	players.append(host_player)

	lobby_created.emit(friend_code)
	friend_code_changed.emit(friend_code)
	player_joined.emit(host_player.duplicate_info())
	local_player_joined.emit(host_player.duplicate_info())
	host_changed.emit(host_player.duplicate_info())
	local_player_slot_created.emit(host_player.duplicate_info())
	_emit_lobby_updated()
	_sync_lobby_state()
	return true


func join_lobby(code_or_address := "", p_port := DEFAULT_PORT, mode := MODE_LOCAL) -> bool:
	var normalized_mode := _normalize_mode(mode)
	if normalized_mode == MODE_LOCAL:
		if not lobby_open:
			return host_lobby(MODE_LOCAL, p_port)
		return join_local_player(_next_local_input_index(), -1) > 0

	_pending_join_address = str(code_or_address).strip_edges()
	_pending_join_mode = normalized_mode
	_has_joined_remote_lobby = false
	_reset_lobby_state()
	transport_mode = normalized_mode
	port = p_port
	direct_ip_address = _pending_join_address

	var network := _network()
	if network == null:
		lobby_join_failed.emit("NetworkManager is not available.")
		return false

	if not network.join_session(_pending_join_address, p_port, normalized_mode):
		lobby_join_failed.emit("Could not join session.")
		return false

	return true


func host_lan_lobby(p_port := DEFAULT_PORT) -> bool:
	return host_lobby(MODE_LAN, p_port)


func join_lan_lobby(address, p_port := DEFAULT_PORT) -> bool:
	return join_lobby(str(address), p_port, MODE_LAN)


func host_direct_ip_lobby(p_port := DEFAULT_PORT) -> bool:
	return host_lobby(MODE_DIRECT_IP, p_port)


func join_direct_ip_lobby(address, p_port := DEFAULT_PORT) -> bool:
	return join_lobby(str(address), p_port, MODE_DIRECT_IP)


func join_local_player(input_index, controller_id) -> int:
	if transport_mode != MODE_LOCAL and not _is_network_host():
		var network := _network()
		if network != null:
			network.send_rpc(HOST_PEER_ID, "lobby_join_request", ["Player", int(input_index), int(controller_id)])
		return 0

	if not can_add_local_player():
		lobby_full.emit()
		return 0

	var player_id := _allocate_player_id()
	if player_id == 0:
		lobby_full.emit()
		return 0

	var player := _make_player(player_id, _local_peer_id(), "Player %d" % player_id, false, true, int(input_index), int(controller_id))
	player.keyboard_assigned = player_id == 1 and int(controller_id) < 0

	if match_running:
		player.accepted = false
		player.active = false
		pending_players.append(player)
		pending_player_joined.emit(player.duplicate_info())
	else:
		players.append(player)
		player_joined.emit(player.duplicate_info())
		local_player_joined.emit(player.duplicate_info())
		local_player_slot_created.emit(player.duplicate_info())

	_emit_lobby_updated()
	_sync_lobby_state()
	return player.player_id


func remove_local_player(player_id) -> void:
	var id := int(player_id)
	var player := _find_player(id)
	if player == null:
		return
	if player.is_host and players.size() > 1 and transport_mode != MODE_LOCAL:
		handle_host_migration_failed("Host migration failed. Returning to main menu...")
		return

	_remove_player(id)
	local_player_slot_removed.emit(id)
	_migrate_host_if_needed()
	_emit_lobby_updated()
	_sync_lobby_state()


func leave_lobby() -> void:
	if not lobby_open and players.is_empty() and pending_players.is_empty():
		return

	_intentional_disconnect = true
	var network := _network()
	if network != null and transport_mode != MODE_LOCAL and not _is_network_host():
		network.send_rpc(HOST_PEER_ID, "lobby_leave_request", [])

	_reset_lobby_state()
	if network != null:
		network.disconnect_session()
	main_menu_return_requested.emit()
	returned_to_main_menu.emit()


func return_to_main_menu() -> void:
	var network := _network()
	if network != null and transport_mode != MODE_LOCAL and _is_network_host():
		network.broadcast_rpc("lobby_closed", ["Host closed the lobby."])
	leave_lobby()


func handle_host_migration_failed(reason := "Host migration failed. Returning to main menu...") -> void:
	if _host_migration_failure_in_progress:
		return
	_host_migration_failure_in_progress = true
	print("Host migration failed")
	lobby_join_failed.emit(reason)
	var match_manager := get_node_or_null("/root/MatchManager")
	if match_manager != null and match_manager.has_method("handle_host_migration_failed"):
		match_manager.call("handle_host_migration_failed", reason, HOST_MIGRATION_FAILURE_DELAY)
	else:
		reset_lobby_state_for_recovery()


func reset_lobby_state_for_recovery() -> void:
	_intentional_disconnect = true
	_reset_lobby_state()
	_host_migration_failure_in_progress = false
	print("Lobby state reset")


func set_ready(player_id, ready) -> void:
	var id := int(player_id)
	var player := _find_player(id)
	if player == null:
		return

	if transport_mode != MODE_LOCAL and not _is_network_host():
		var network := _network()
		if network != null and player.is_local:
			network.send_rpc(HOST_PEER_ID, "lobby_ready_request", [id, bool(ready)])
		return

	if not _can_control_player(player):
		return

	player.ready = bool(ready)
	ready_changed.emit(player.duplicate_info())
	_emit_lobby_updated()
	_sync_lobby_state()


func begin_game() -> bool:
	print("Start game requested by host")
	if not is_local_player_host():
		var network := _network()
		if network != null and transport_mode != MODE_LOCAL:
			network.send_rpc(HOST_PEER_ID, "lobby_begin_game_request", [])
		return false
	if not is_everyone_ready():
		lobby_join_failed.emit("All non-host players must be ready before the game can begin.")
		return false

	match_running = true
	match_started = true
	lobby_open = true
	for player in players:
		player.ready = true
		player.active = player.accepted and player.connected
	match_begin_requested.emit()
	_emit_lobby_updated()
	_sync_lobby_state()
	return true


func end_match() -> void:
	if not is_local_player_host():
		var network := _network()
		if network != null and transport_mode != MODE_LOCAL:
			network.send_rpc(HOST_PEER_ID, "lobby_end_match_request", [])
		return
	match_running = false
	match_started = false
	for player in players:
		player.ready = player.is_host
		player.active = player.accepted and player.connected
	match_end_requested.emit()
	_emit_lobby_updated()
	_sync_lobby_state()


func accept_pending_player(player_id) -> void:
	if not is_local_player_host():
		var network := _network()
		if network != null and transport_mode != MODE_LOCAL:
			network.send_rpc(HOST_PEER_ID, "lobby_accept_pending_request", [int(player_id)])
		return

	if not can_accept_remote_player():
		lobby_full.emit()
		return

	var pending := _find_pending_player(int(player_id))
	if pending == null:
		return
	if not pending.connected:
		pending_players.erase(pending)
		player_declined.emit(pending.duplicate_info())
		lobby_join_failed.emit("Pending player is no longer connected.")
		_emit_lobby_updated()
		_sync_lobby_state()
		return
	pending_players.erase(pending)
	pending.accepted = true
	pending.active = true
	pending.ready = true
	players.append(pending)
	player_accepted.emit(pending.duplicate_info())
	if pending.is_local:
		local_player_joined.emit(pending.duplicate_info())
		local_player_slot_created.emit(pending.duplicate_info())
	else:
		remote_player_joined.emit(pending.duplicate_info())
	_emit_lobby_updated()
	_sync_lobby_state()


func decline_pending_player(player_id) -> void:
	if not is_local_player_host():
		return
	var pending := _find_pending_player(int(player_id))
	if pending == null:
		return
	pending_players.erase(pending)
	player_declined.emit(pending.duplicate_info())
	if pending.is_local:
		local_player_slot_removed.emit(pending.player_id)
	_emit_lobby_updated()
	_sync_lobby_state()


func is_everyone_ready() -> bool:
	if players.size() < min_players:
		return false
	for player in players:
		if player.active and player.accepted and player.connected and not player.is_host and not player.ready:
			return false
	return true


func send_chat_message(message: String) -> bool:
	var clean_message := message.strip_edges().left(200)
	if clean_message.is_empty():
		return false

	var sender := _get_primary_local_player()
	if sender == null:
		return false

	if transport_mode != MODE_LOCAL and not _is_network_host():
		var network := _network()
		if network != null:
			network.send_rpc(HOST_PEER_ID, "lobby_chat_request", [sender.player_id, sender.player_name, clean_message])
		return true

	_add_chat_message(sender.player_id, sender.player_name, clean_message, true)
	return true


func is_local_player_host() -> bool:
	if transport_mode == MODE_LOCAL:
		for player in players:
			if player.is_host and player.is_local:
				return true
		return false
	var network := _network()
	return network != null and network.is_host()


func get_players() -> Array[PlayerInfo]:
	return _duplicate_players(players)


func get_pending_players() -> Array[PlayerInfo]:
	return _duplicate_players(pending_players)


func get_chat_messages() -> Array[Dictionary]:
	return _duplicate_chat_messages(chat_messages)


func get_active_player_count() -> int:
	var count := 0
	for player in players:
		if player.active and player.accepted and player.connected:
			count += 1
	return count


func can_add_local_player() -> bool:
	return local_coop_enabled and (players.size() + pending_players.size()) < max_players


func can_accept_remote_player() -> bool:
	return get_active_player_count() < max_players


func get_host_address() -> String:
	return direct_ip_address


func get_port() -> int:
	return port


func get_transport_mode() -> String:
	return transport_mode


func get_lobby_data() -> LobbyData:
	var data := LobbyData.new()
	data.host_id = host_id
	data.host_peer_id = host_peer_id
	data.friend_code = friend_code
	data.direct_ip_address = direct_ip_address
	data.port = port
	data.transport_mode = transport_mode
	data.match_running = match_running
	data.match_started = match_started
	data.lobby_open = lobby_open
	data.max_players = max_players
	data.min_players = min_players
	data.local_coop_enabled = local_coop_enabled
	data.lan_enabled = lan_enabled
	data.direct_ip_enabled = direct_ip_enabled
	data.players = _duplicate_players(players)
	data.pending_players = _duplicate_players(pending_players)
	data.chat_messages = _duplicate_chat_messages(chat_messages)
	return data


func _on_local_join_requested(input_index: int, controller_id: int) -> void:
	join_local_player(input_index, controller_id)


func _on_network_connected() -> void:
	var network := _network()
	if network == null or network.is_host() or transport_mode == MODE_LOCAL:
		return
	network.send_rpc(HOST_PEER_ID, "lobby_join_request", ["Player", 0, -1])


func _on_network_disconnected() -> void:
	if _intentional_disconnect:
		_intentional_disconnect = false
		return
	if transport_mode != MODE_LOCAL:
		handle_host_migration_failed("Host migration failed. Returning to main menu...")


func _on_network_connection_failed(reason: String) -> void:
	lobby_join_failed.emit(reason)


func _on_network_peer_disconnected(peer_id: int) -> void:
	if not _is_network_host():
		return
	var removed_any := _remove_players_for_peer(peer_id)
	if removed_any:
		_migrate_host_if_needed()
		_emit_lobby_updated()
		_sync_lobby_state()


func _on_network_message_received(method_name: String, args: Array, sender_peer_id: int) -> void:
	match method_name:
		"lobby_join_request":
			if _is_network_host():
				var requested_name := str(args[0]) if args.size() > 0 else "Player"
				var input_index := int(args[1]) if args.size() > 1 else -1
				var controller_id := int(args[2]) if args.size() > 2 else -1
				_handle_remote_join_request(sender_peer_id, requested_name, input_index, controller_id)
		"lobby_ready_request":
			if _is_network_host() and args.size() >= 2:
				_set_ready_for_peer(sender_peer_id, int(args[0]), bool(args[1]))
		"lobby_leave_request":
			if _is_network_host():
				if _remove_players_for_peer(sender_peer_id):
					_emit_lobby_updated()
					_sync_lobby_state()
		"lobby_begin_game_request":
			if _is_network_host():
				begin_game()
		"lobby_end_match_request":
			if _is_network_host():
				end_match()
		"lobby_accept_pending_request":
			if _is_network_host() and args.size() > 0:
				accept_pending_player(int(args[0]))
		"lobby_state_sync":
			if not _is_network_host() and args.size() > 0 and args[0] is Dictionary:
				_apply_lobby_state(LobbyData.from_dict(args[0]))
		"lobby_chat_request":
			if _is_network_host() and args.size() >= 3:
				_add_chat_message(int(args[0]), str(args[1]), str(args[2]), true)
		"lobby_chat_message":
			if args.size() >= 3:
				_add_chat_message(int(args[0]), str(args[1]), str(args[2]), false)
		"lobby_join_failed":
			var reason := str(args[0]) if args.size() > 0 else "Join failed."
			lobby_join_failed.emit(reason)
		"lobby_closed":
			var reason := str(args[0]) if args.size() > 0 else "Lobby closed."
			lobby_join_failed.emit(reason)
			_reset_lobby_state()
			main_menu_return_requested.emit()
			returned_to_main_menu.emit()


func _handle_remote_join_request(peer_id: int, requested_name: String, input_index: int = -1, controller_id: int = -1) -> void:
	if get_active_player_count() >= max_players:
		var network := _network()
		if network != null:
			network.send_rpc(peer_id, "lobby_join_failed", ["Lobby is full."])
		lobby_full.emit()
		return

	var player_id := _allocate_player_id()
	if player_id == 0:
		var network := _network()
		if network != null:
			network.send_rpc(peer_id, "lobby_join_failed", ["Lobby is full."])
		lobby_full.emit()
		return

	var player_name := requested_name.strip_edges()
	if player_name.is_empty() or player_name == "Player":
		player_name = "Player %d" % player_id

	var player := _make_player(player_id, peer_id, player_name.left(18), false, false, input_index, controller_id)
	player.is_remote = true
	player.ready = false

	if match_running:
		player.accepted = false
		player.active = false
		pending_players.append(player)
		pending_player_joined.emit(player.duplicate_info())
	else:
		players.append(player)
		player_joined.emit(player.duplicate_info())
		remote_player_joined.emit(player.duplicate_info())

	_emit_lobby_updated()
	_sync_lobby_state()


func _set_ready_for_peer(peer_id: int, requested_player_id: int, ready: bool) -> void:
	var player := _find_player(requested_player_id)
	if player == null or player.peer_id != peer_id:
		player = _find_first_player_for_peer(peer_id)
	if player == null:
		return
	player.ready = ready
	ready_changed.emit(player.duplicate_info())
	_emit_lobby_updated()
	_sync_lobby_state()


func _apply_lobby_state(lobby_data: LobbyData) -> void:
	var was_running := match_running
	var old_host_id := host_id
	var old_local_was_active := _local_player_exists_in(players)
	var local_peer_id := _local_peer_id()
	var old_local_player_ids := {}
	for player in players:
		if player.is_local:
			old_local_player_ids[player.player_id] = true

	host_id = lobby_data.host_id
	host_peer_id = lobby_data.host_peer_id
	friend_code = lobby_data.friend_code
	direct_ip_address = lobby_data.direct_ip_address
	port = lobby_data.port
	transport_mode = lobby_data.transport_mode
	match_running = lobby_data.match_running
	match_started = lobby_data.match_started
	lobby_open = lobby_data.lobby_open
	max_players = lobby_data.max_players
	min_players = lobby_data.min_players
	local_coop_enabled = lobby_data.local_coop_enabled
	lan_enabled = lobby_data.lan_enabled
	direct_ip_enabled = lobby_data.direct_ip_enabled
	players = _duplicate_players(lobby_data.players)
	pending_players = _duplicate_players(lobby_data.pending_players)
	chat_messages = _duplicate_chat_messages(lobby_data.chat_messages)

	for player in players:
		_normalize_player_for_local_peer(player, local_peer_id)
	for player in pending_players:
		_normalize_player_for_local_peer(player, local_peer_id)

	var current_local_player_ids := {}
	for player in players:
		if player.is_local:
			current_local_player_ids[player.player_id] = true
			local_player_slot_created.emit(player.duplicate_info())

	for player_id in old_local_player_ids.keys():
		if not current_local_player_ids.has(player_id):
			local_player_slot_removed.emit(int(player_id))

	if not _has_joined_remote_lobby and (_local_player_exists_in(players) or _local_player_exists_in(pending_players)):
		_has_joined_remote_lobby = true
		lobby_joined.emit(get_lobby_data())

	if old_host_id != 0 and old_host_id != host_id:
		var host := _find_player(host_id)
		if host != null:
			host_changed.emit(host.duplicate_info())

	_emit_lobby_updated()

	var local_is_active := _local_player_exists_in(players)
	if match_running and local_is_active and (not was_running or not old_local_was_active):
		var local_player := _get_primary_local_player()
		if local_player != null:
			accepted_into_match.emit(local_player.player_id)
		match_begin_requested.emit()
	elif was_running and not match_running:
		match_end_requested.emit()


func _normalize_player_for_local_peer(player: PlayerInfo, local_peer_id: int) -> void:
	player.is_local = player.peer_id == local_peer_id
	player.is_remote = not player.is_local
	player.is_host = player.player_id == host_id


func _local_player_exists_in(source: Array[PlayerInfo]) -> bool:
	for player in source:
		if player.is_local:
			return true
	return false


func _sync_lobby_state() -> void:
	if transport_mode == MODE_LOCAL:
		return
	if not _is_network_host():
		return
	var network := _network()
	if network != null:
		network.broadcast_rpc("lobby_state_sync", [get_lobby_data().to_dict()])
		print("Lobby state synced")


func _emit_lobby_updated() -> void:
	var ready_now := is_everyone_ready()
	if ready_now != _last_all_players_ready:
		_last_all_players_ready = ready_now
		all_players_ready_changed.emit(ready_now)
	lobby_updated.emit(get_lobby_data())


func _add_chat_message(sender_id: int, sender_name: String, message: String, broadcast: bool) -> void:
	var clean_message := message.strip_edges().left(200)
	if clean_message.is_empty():
		return
	var clean_name := sender_name.strip_edges().left(24)
	if clean_name.is_empty():
		clean_name = "Player %d" % sender_id
	var entry := {
		"sender_id": sender_id,
		"sender_name": clean_name,
		"message": clean_message,
	}
	chat_messages.append(entry)
	if chat_messages.size() > 50:
		chat_messages.remove_at(0)
	chat_message_received.emit(sender_id, clean_name, clean_message)
	if broadcast and transport_mode != MODE_LOCAL and _is_network_host():
		var network := _network()
		if network != null:
			network.broadcast_rpc("lobby_chat_message", [sender_id, clean_name, clean_message])
	_emit_lobby_updated()


func _make_player(player_id: int, peer_id: int, player_name: String, is_host_player: bool, is_local_player: bool, input_index: int, controller_id: int) -> PlayerInfo:
	var player := PlayerInfo.new()
	player.player_id = player_id
	player.peer_id = peer_id
	player.player_name = player_name
	player.ready = is_host_player
	player.accepted = true
	player.connected = true
	player.is_host = is_host_player
	player.is_local = is_local_player
	player.is_remote = not is_local_player
	player.local_input_index = input_index
	player.controller_id = controller_id
	player.keyboard_assigned = input_index == 0 and controller_id < 0
	player.active = true
	return player


func _allocate_player_id() -> int:
	var used := {}
	for player in players:
		used[player.player_id] = true
	for player in pending_players:
		used[player.player_id] = true
	for id in range(1, max_players + 1):
		if not used.has(id):
			return id
	return 0


func _remove_player(player_id: int) -> bool:
	var player := _find_player(player_id)
	if player != null:
		players.erase(player)
		player_left.emit(player.duplicate_info())
		if player.is_local:
			local_player_removed.emit(player.duplicate_info())
		else:
			remote_player_left.emit(player.duplicate_info())
		return true

	var pending := _find_pending_player(player_id)
	if pending != null:
		pending_players.erase(pending)
		player_declined.emit(pending.duplicate_info())
		return true
	return false


func _remove_players_for_peer(peer_id: int) -> bool:
	var removed := false
	for index in range(players.size() - 1, -1, -1):
		var player := players[index]
		if player.peer_id == peer_id:
			players.remove_at(index)
			player_left.emit(player.duplicate_info())
			remote_player_left.emit(player.duplicate_info())
			removed = true
	for index in range(pending_players.size() - 1, -1, -1):
		var player := pending_players[index]
		if player.peer_id == peer_id:
			pending_players.remove_at(index)
			player_declined.emit(player.duplicate_info())
			removed = true
	return removed


func _migrate_host_if_needed() -> void:
	var host_candidates: Array[PlayerInfo] = []
	for player in players:
		if player.active and player.accepted and player.connected:
			host_candidates.append(player)

	if host_candidates.is_empty():
		handle_host_migration_failed("Host migration failed. Returning to main menu...")
		return

	if _find_player(host_id) != null:
		return

	host_candidates.sort_custom(func(a: PlayerInfo, b: PlayerInfo) -> bool: return a.player_id < b.player_id)
	var new_host := host_candidates[0]
	host_id = new_host.player_id
	host_peer_id = new_host.peer_id
	for player in players:
		player.is_host = player.player_id == host_id
	new_host.ready = true
	host_changed.emit(new_host.duplicate_info())
	# ENet cannot move the physical server role to another machine. If the
	# original LAN/direct-IP host is gone, clients should reconnect to a new host.


func _reset_lobby_state() -> void:
	for player in players:
		if player.is_local:
			local_player_slot_removed.emit(player.player_id)
	for player in pending_players:
		if player.is_local:
			local_player_slot_removed.emit(player.player_id)
	host_id = 0
	host_peer_id = 0
	players.clear()
	pending_players.clear()
	chat_messages.clear()
	friend_code = ""
	direct_ip_address = ""
	port = DEFAULT_PORT
	transport_mode = MODE_LOCAL
	match_running = false
	match_started = false
	lobby_open = false
	_has_joined_remote_lobby = false
	_last_all_players_ready = false
	_host_migration_failure_in_progress = false


func _find_player(player_id: int) -> PlayerInfo:
	for player in players:
		if player.player_id == player_id:
			return player
	return null


func _find_pending_player(player_id: int) -> PlayerInfo:
	for player in pending_players:
		if player.player_id == player_id:
			return player
	return null


func _find_first_player_for_peer(peer_id: int) -> PlayerInfo:
	for player in players:
		if player.peer_id == peer_id:
			return player
	return null


func _duplicate_players(source: Array[PlayerInfo]) -> Array[PlayerInfo]:
	var copy: Array[PlayerInfo] = []
	for player in source:
		copy.append(player.duplicate_info())
	return copy


func _duplicate_chat_messages(source: Array[Dictionary]) -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for message in source:
		copy.append(message.duplicate(true))
	return copy


func _get_primary_local_player() -> PlayerInfo:
	for player in players:
		if player.is_local:
			return player
	for player in pending_players:
		if player.is_local:
			return player
	return null


func _can_control_player(player: PlayerInfo) -> bool:
	return player.is_local or is_local_player_host()


func _is_network_host() -> bool:
	var network := _network()
	return network != null and network.is_host()


func _local_peer_id() -> int:
	var network := _network()
	return network.get_local_peer_id() if network != null else 1


func _network() -> Node:
	return get_node_or_null("/root/NetworkManager")


func _normalize_mode(mode) -> String:
	match str(mode):
		MODE_LAN:
			return MODE_LAN
		MODE_DIRECT_IP:
			return MODE_DIRECT_IP
		_:
			return MODE_LOCAL


func _generate_friend_code() -> String:
	const CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var code := ""
	for _i in range(6):
		code += CHARS[randi() % CHARS.length()]
	return code


func _next_local_input_index() -> int:
	var used := {}
	for player in players:
		if player.is_local:
			used[player.local_input_index] = true
	for player in pending_players:
		if player.is_local:
			used[player.local_input_index] = true
	for index in range(max_players):
		if not used.has(index):
			return index
	return 0
