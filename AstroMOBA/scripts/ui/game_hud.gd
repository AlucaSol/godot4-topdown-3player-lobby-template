class_name GameHUD
extends CanvasLayer

signal pause_requested

@onready var pause_button: Button = $Root/PauseButton
@onready var status_label: Label = $Root/StatusLabel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	pause_button.pressed.connect(_on_pause_pressed)
	status_label.visible = false

	var match_manager := get_node_or_null("/root/MatchManager")
	if match_manager != null and match_manager.has_signal("host_migration_failed"):
		match_manager.connect("host_migration_failed", _on_host_migration_failed)


func show_status(message: String) -> void:
	status_label.text = message
	status_label.visible = not message.strip_edges().is_empty()


func clear_status() -> void:
	show_status("")


func _on_pause_pressed() -> void:
	pause_requested.emit()


func _on_host_migration_failed(reason: String, _delay_seconds: float) -> void:
	show_status(reason)
