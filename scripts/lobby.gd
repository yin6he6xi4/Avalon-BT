extends Control

var _name_fields: Array = []

func _ready() -> void:
	GameManager.make_bg(self)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left  = 40
	scroll.offset_right = -40
	scroll.offset_top   = 30
	scroll.offset_bottom = -30
	add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(640, 0)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 16)
	scroll.add_child(vbox)

	# 標題
	var count := GameManager.player_count
	var title := GameManager.make_label("輸入 %d 位玩家名稱" % count, 32, GameManager.COLOR_GOLD)
	title.custom_minimum_size = Vector2(0, 56)
	vbox.add_child(title)

	vbox.add_child(GameManager.make_separator())

	# 角色配置說明
	var pool: Dictionary = GameManager.ROLE_POOLS[count]
	var good_names := _roles_to_str(pool["good"])
	var evil_names := _roles_to_str(pool["evil"])
	var cfg_lbl := GameManager.make_label(
		"正義方：%s\n邪惡方：%s" % [good_names, evil_names],
		17, Color(0.75, 0.75, 0.75))
	vbox.add_child(cfg_lbl)

	vbox.add_child(GameManager.make_separator())

	# 名稱輸入欄位
	for i in count:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		vbox.add_child(row)

		var idx_lbl := Label.new()
		idx_lbl.text = "玩家 %d" % (i + 1)
		idx_lbl.custom_minimum_size = Vector2(80, 0)
		idx_lbl.add_theme_font_size_override("font_size", 18)
		idx_lbl.add_theme_color_override("font_color", GameManager.COLOR_TEXT)
		idx_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(idx_lbl)

		var field := LineEdit.new()
		field.placeholder_text = "輸入名稱..."
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.custom_minimum_size = Vector2(0, 48)
		field.add_theme_font_size_override("font_size", 18)
		row.add_child(field)
		_name_fields.append(field)

	vbox.add_child(GameManager.make_separator())

	# 開始按鈕
	var start_btn := GameManager.make_button("開始遊戲 →", GameManager.COLOR_GOOD)
	start_btn.custom_minimum_size = Vector2(0, 64)
	start_btn.pressed.connect(_on_start)
	vbox.add_child(start_btn)

	# 返回
	var back_btn := GameManager.make_button("← 返回", GameManager.COLOR_PANEL)
	back_btn.custom_minimum_size = Vector2(0, 48)
	back_btn.pressed.connect(_on_back)
	vbox.add_child(back_btn)

func _roles_to_str(roles: Array) -> String:
	var names: Array = []
	for r in roles:
		names.append(GameManager.ROLES[r]["name_zh"])
	return "、".join(names)

func _on_start() -> void:
	# 驗證所有欄位有填名字
	var names: Array = []
	for field in _name_fields:
		var line_edit := field as LineEdit
		var n: String = line_edit.text.strip_edges()
		if n.is_empty():
			line_edit.placeholder_text = "⚠ 請填入名稱！"
			return
		names.append(n)

	# 洗牌角色
	var count := GameManager.player_count
	var pool: Dictionary = GameManager.ROLE_POOLS[count]
	var roles: Array = (pool["good"] as Array).duplicate() + (pool["evil"] as Array).duplicate()
	roles.shuffle()

	GameManager.setup_game(count, names, roles)
	get_tree().change_scene_to_file("res://scenes/role_reveal.tscn")

func _on_back() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
