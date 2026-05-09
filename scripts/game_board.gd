extends Control

func _ready() -> void:
	# 檢查遊戲是否已結束
	var winner := GameManager.check_winner()
	if winner == "evil":
		GameManager.final_winner = "evil"
		get_tree().change_scene_to_file("res://scenes/end_game.tscn")
		return
	if winner == "assassination":
		get_tree().change_scene_to_file("res://scenes/assassination.tscn")
		return

	GameManager.make_bg(self)
	_build_ui()

func _build_ui() -> void:
	if NetworkManager.is_host():
		NetworkManager.send_game_state("game_board")

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left   = 30
	scroll.offset_right  = -30
	scroll.offset_top    = 30
	scroll.offset_bottom = -30
	add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(660, 0)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 20)
	scroll.add_child(vbox)

	# 標題
	var title := GameManager.make_label("⚔  阿瓦隆", 36, GameManager.COLOR_GOLD)
	title.custom_minimum_size = Vector2(0, 60)
	vbox.add_child(title)

	vbox.add_child(GameManager.make_separator())

	# 回合與分數
	var round_lbl := GameManager.make_label(
		"第 %d / 5 回合" % (GameManager.current_round + 1), 26, GameManager.COLOR_TEXT)
	vbox.add_child(round_lbl)

	var score_lbl := GameManager.make_label(
		"正義方  %d  勝　｜　邪惡方  %d  勝" % [
			GameManager.get_good_wins(), GameManager.get_evil_wins()],
		20, GameManager.COLOR_TEXT)
	vbox.add_child(score_lbl)

	# 投票失敗計數
	var vote_color := GameManager.COLOR_EVIL if GameManager.vote_fail_count >= 3 else Color(0.7, 0.7, 0.7)
	var vote_lbl := GameManager.make_label(
		"連續投票失敗：%d / 5　（達5次邪惡方勝）" % GameManager.vote_fail_count,
		17, vote_color)
	vbox.add_child(vote_lbl)

	vbox.add_child(GameManager.make_separator())

	# 任務結果槽
	var mission_lbl := GameManager.make_label("任務記錄", 20, Color(0.7, 0.7, 0.7))
	vbox.add_child(mission_lbl)

	var slots := HBoxContainer.new()
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.add_theme_constant_override("separation", 12)
	vbox.add_child(slots)

	for i in 5:
		var slot := _make_slot(i)
		slots.add_child(slot)

	vbox.add_child(GameManager.make_separator())

	# 本回合資訊
	var leader_lbl := GameManager.make_label(
		"本回合領袖：%s" % GameManager.get_leader_name(), 24, GameManager.COLOR_GOLD)
	vbox.add_child(leader_lbl)

	var size_lbl := GameManager.make_label(
		"需選 %d 人出任務" % GameManager.get_mission_size(), 20, GameManager.COLOR_TEXT)
	vbox.add_child(size_lbl)

	vbox.add_child(GameManager.make_separator())

	# 玩家列表
	var players_lbl := GameManager.make_label("玩家列表", 18, Color(0.6, 0.6, 0.6))
	vbox.add_child(players_lbl)

	for i in GameManager.player_count:
		var p: Dictionary = GameManager.players[i]
		var tag: String = "  ★ 領袖" if i == GameManager.current_leader else ""
		var p_lbl := GameManager.make_label(
			"%d. %s%s" % [i + 1, p["name"], tag],
			18, GameManager.COLOR_GOLD if i == GameManager.current_leader else GameManager.COLOR_TEXT)
		vbox.add_child(p_lbl)

	vbox.add_child(GameManager.make_separator())

	# 開始選人按鈕
	var go_btn := GameManager.make_button(
		"領袖 %s 開始選人 →" % GameManager.get_leader_name(), GameManager.COLOR_GOOD)
	go_btn.custom_minimum_size = Vector2(0, 70)
	go_btn.pressed.connect(_on_select_team)
	vbox.add_child(go_btn)

func _make_slot(index: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(90, 90)

	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(10)

	if index < GameManager.mission_results.size():
		var success: bool = GameManager.mission_results[index]
		style.bg_color = GameManager.COLOR_GOOD if success else GameManager.COLOR_EVIL
	elif index == GameManager.current_round:
		style.bg_color = GameManager.COLOR_GOLD
	else:
		style.bg_color = Color(0.2, 0.2, 0.3)

	panel.add_theme_stylebox_override("panel", style)

	var lbl := Label.new()
	if index < GameManager.mission_results.size():
		lbl.text = "成功" if GameManager.mission_results[index] else "失敗"
		lbl.add_theme_color_override("font_color", Color.WHITE)
	elif index == GameManager.current_round:
		lbl.text = "本\n回合"
		lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	else:
		lbl.text = str(index + 1)
		lbl.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(lbl)
	return panel

func _on_select_team() -> void:
	get_tree().change_scene_to_file("res://scenes/team_select.tscn")
