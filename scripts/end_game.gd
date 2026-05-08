extends Control

func _ready() -> void:
	GameManager.make_bg(self)
	_build_ui()

func _build_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left   = 40
	scroll.offset_right  = -40
	scroll.offset_top    = 30
	scroll.offset_bottom = -30
	add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(640, 0)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 20)
	scroll.add_child(vbox)

	var winner := GameManager.final_winner

	# ── 勝負宣告 ─────────────────────────────────────────────────────────────
	var banner_color := GameManager.COLOR_GOOD if winner == "good" else GameManager.COLOR_EVIL
	var banner_bg := PanelContainer.new()
	banner_bg.custom_minimum_size = Vector2(0, 140)
	var banner_style := StyleBoxFlat.new()
	banner_style.bg_color = banner_color
	banner_style.set_corner_radius_all(12)
	banner_style.content_margin_top    = 20
	banner_style.content_margin_bottom = 20
	banner_bg.add_theme_stylebox_override("panel", banner_style)
	vbox.add_child(banner_bg)

	var banner_inner := VBoxContainer.new()
	banner_inner.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_bg.add_child(banner_inner)

	if winner == "good":
		var w_lbl := GameManager.make_label("正義方獲勝！", 44, Color.WHITE)
		banner_inner.add_child(w_lbl)
		var sub := GameManager.make_label("Good Triumphs!", 22, Color(0.9, 1.0, 0.9))
		banner_inner.add_child(sub)
	else:
		var w_lbl := GameManager.make_label("邪惡方獲勝！", 44, Color.WHITE)
		banner_inner.add_child(w_lbl)
		var sub := GameManager.make_label("Evil Prevails!", 22, Color(1.0, 0.9, 0.9))
		banner_inner.add_child(sub)

	vbox.add_child(GameManager.make_separator())

	# ── 任務結果回顧 ──────────────────────────────────────────────────────────
	var score_lbl := GameManager.make_label(
		"任務紀錄：正義 %d 勝　邪惡 %d 勝" % [
			GameManager.get_good_wins(), GameManager.get_evil_wins()],
		20, GameManager.COLOR_TEXT)
	vbox.add_child(score_lbl)

	if GameManager.vote_fail_count >= 5:
		var vf_lbl := GameManager.make_label(
			"⚠ 投票連續失敗 5 次 → 邪惡方直接獲勝", 18, GameManager.COLOR_EVIL)
		vbox.add_child(vf_lbl)

	vbox.add_child(GameManager.make_separator())

	# ── 揭示所有角色 ──────────────────────────────────────────────────────────
	var reveal_lbl := GameManager.make_label("所有玩家角色揭曉", 24, GameManager.COLOR_GOLD)
	vbox.add_child(reveal_lbl)

	for i in GameManager.player_count:
		var p: Dictionary = GameManager.players[i]
		var role:    String     = p["role"]
		var data:    Dictionary = GameManager.ROLES[role]
		var is_good: bool       = (data["team"] as String) == "good"
		var color := GameManager.COLOR_GOOD if is_good else GameManager.COLOR_EVIL

		var row := PanelContainer.new()
		row.custom_minimum_size = Vector2(0, 64)
		var row_style := StyleBoxFlat.new()
		row_style.bg_color = color.darkened(0.5)
		row_style.set_corner_radius_all(8)
		row_style.content_margin_left   = 16
		row_style.content_margin_right  = 16
		row_style.content_margin_top    = 8
		row_style.content_margin_bottom = 8
		row.add_theme_stylebox_override("panel", row_style)
		vbox.add_child(row)

		var row_inner := HBoxContainer.new()
		row_inner.add_theme_constant_override("separation", 12)
		row.add_child(row_inner)

		var name_lbl := Label.new()
		name_lbl.text = "%d. %s" % [i + 1, p["name"]]
		name_lbl.custom_minimum_size = Vector2(180, 0)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 18)
		name_lbl.add_theme_color_override("font_color", GameManager.COLOR_TEXT)
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row_inner.add_child(name_lbl)

		var role_lbl := Label.new()
		role_lbl.text = data["name_zh"]
		role_lbl.add_theme_font_size_override("font_size", 18)
		role_lbl.add_theme_color_override("font_color", color)
		role_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row_inner.add_child(role_lbl)

		var team_lbl := Label.new()
		team_lbl.text = "正義" if is_good else "邪惡"
		team_lbl.add_theme_font_size_override("font_size", 15)
		team_lbl.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		team_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row_inner.add_child(team_lbl)

	vbox.add_child(GameManager.make_separator())

	# ── 按鈕 ─────────────────────────────────────────────────────────────────
	var replay_btn := GameManager.make_button("再玩一次", GameManager.COLOR_GOOD)
	replay_btn.custom_minimum_size = Vector2(0, 64)
	replay_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	vbox.add_child(replay_btn)
