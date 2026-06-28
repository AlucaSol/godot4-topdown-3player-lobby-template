extends SceneTree

const ADDRESS := "127.0.0.1"
const PORT := 7777
const TIMEOUT_MSEC := 12000

var _failure_reason := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame

	var lobby: Node = root.get_node_or_null("/root/LobbyManager")
	var network: Node = root.get_node_or_null("/root/NetworkManager")
	if lobby == null or network == null:
		print("CLIENT_PROBE_FAIL: required autoload missing")
		quit(1)
		return

	lobby.connect("lobby_join_failed", _on_lobby_join_failed)
	network.connect("connection_failed", _on_connection_failed)

	print("CLIENT_PROBE_JOIN: %s:%d" % [ADDRESS, PORT])
	if not bool(lobby.call("join_direct_ip_lobby", ADDRESS, PORT)):
		print("CLIENT_PROBE_FAIL: join_direct_ip_lobby failed")
		quit(1)
		return

	var deadline := Time.get_ticks_msec() + TIMEOUT_MSEC
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not _failure_reason.is_empty():
			print("CLIENT_PROBE_FAIL: %s" % _failure_reason)
			quit(1)
			return
		if _is_joined_lobby(lobby):
			print("CLIENT_PROBE_PASS: joined lobby")
			lobby.call("return_to_main_menu")
			await process_frame
			quit(0)
			return

	print("CLIENT_PROBE_FAIL: timed out waiting for lobby sync")
	lobby.call("return_to_main_menu")
	await process_frame
	quit(1)


func _on_lobby_join_failed(reason: String) -> void:
	_failure_reason = reason


func _on_connection_failed(reason: String) -> void:
	_failure_reason = reason


func _is_joined_lobby(lobby: Node) -> bool:
	if int(lobby.call("get_active_player_count")) < 2:
		return false
	var players: Array = lobby.call("get_players")
	for player in players:
		if player.is_local and not player.is_host:
			return true
	return false
