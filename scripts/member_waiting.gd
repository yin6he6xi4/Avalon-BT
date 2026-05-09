extends Control

func _ready() -> void:
	GameManager.make_bg(self)
	_build_ui()
	NetworkManager.game_state_received.connect(_on_game_state)
	NetworkManager.game_end_received.connect(_on_game_end)

func _build_ui() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	vbox.custom_minimum_size = Vector2(560, 0)
	vbox.offset_left   = -280
	vbox.offset_right  =  280
	vbox.offset_top    = -200
	vbox.offset_bottom =  200
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 24)
	add_child(vbox)

	var header := GameManager.make_label("⚔  阿瓦隆", 36, GameManager.COLOR_GOLD)
	vbox.add_child(header)

	vbox.add_child(GameManager.make_separator())

	var waiting := GameManager.make_label("等待結果中...", 24, GameManager.COLOR_TEXT)
	waiting.custom_minimum_size = Vector2(560, 80)
	vbox.add_child(waiting)

	# Score summary
	if not GameManager.mission_results.is_empty():
		var score := GameManager.make_label(
			"正義方 %d 勝　邪惡方 %d 勝" % [
				GameManager.get_good_wins(), GameManager.get_evil_wins()],
			18, Color(0.7, 0.7, 0.7))
		vbox.add_child(score)

func _on_game_state(payload: Dictionary) -> void:
	var phase: String = payload.get("phase", "")

	# Sync local GameManager state from host
	if payload.has("current_round"):
		GameManager.current_round = payload["current_round"]
	if payload.has("current_leader"):
		GameManager.current_leader = payload["current_leader"]
	if payload.has("vote_fail_count"):
		GameManager.vote_fail_count = payload["vote_fail_count"]
	if payload.has("mission_results"):
		GameManager.mission_results = payload["mission_results"]
	if payload.has("current_team"):
		GameManager.current_team = payload["current_team"]

	match phase:
		"game_board":
			get_tree().change_scene_to_file("res://scenes/game_board.tscn")
		"team_select":
			get_tree().change_scene_to_file("res://scenes/team_select.tscn")
		"vote", "vote_result":
			get_tree().change_scene_to_file("res://scenes/vote.tscn")
		"mission", "mission_result":
			get_tree().change_scene_to_file("res://scenes/mission.tscn")
		"assassination":
			get_tree().change_scene_to_file("res://scenes/assassination.tscn")

func _on_game_end(payload: Dictionary) -> void:
	GameManager.final_winner = payload.get("winner", "")
	var final_roles: Array = payload.get("final_roles", [])
	for i in final_roles.size():
		if i < GameManager.players.size():
			GameManager.players[i]["role"] = final_roles[i].get("role", "")
			GameManager.players[i]["team"] = final_roles[i].get("team", "")
	get_tree().change_scene_to_file("res://scenes/end_game.tscn")
