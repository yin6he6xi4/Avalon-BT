extends Control

# 只有被選中的隊員輪流秘密出牌

var _member_step: int = 0   # 目前輪到隊伍中第幾位

# Network
var _my_player_index: int  = -1
var _cards_received:  int  = 0

# UI 節點
var _pass_panel:    VBoxContainer
var _pass_label:    Label
var _ready_btn:     Button

var _card_panel:    VBoxContainer
var _member_label:  Label
var _success_btn:   Button
var _fail_btn:      Button

var _result_panel:  VBoxContainer
var _result_label:  Label
var _result_detail: Label
var _next_btn:      Button

func _ready() -> void:
	GameManager.make_bg(self)
	_build_pass_ui()
	_build_card_ui()
	_build_result_ui()

	if NetworkManager.is_host():
		NetworkManager.send_game_state("mission")
		NetworkManager.player_action_received.connect(_on_player_action_received)
		_show_pass()
	elif NetworkManager.is_member():
		_my_player_index = get_meta("my_player_index", 0)
		# Check if this device's player is on the mission team
		if GameManager.current_team.has(_my_player_index):
			_member_label.text = "%s 的選擇\n（只有你能看見）" % \
				GameManager.players[_my_player_index]["name"] if \
				_my_player_index < GameManager.players.size() else "你的選擇"
			_pass_panel.visible   = false
			_card_panel.visible   = true
			_result_panel.visible = false
		else:
			# Not on mission team — wait for result
			_pass_panel.visible   = false
			_card_panel.visible   = false
			_result_panel.visible = false
			var waiting := GameManager.make_label("等待任務結果...", 22, Color(0.7, 0.7, 0.7))
			waiting.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
			add_child(waiting)
		NetworkManager.game_state_received.connect(_on_game_state_received)
	else:
		_show_pass()

# ── 傳遞手機 ──────────────────────────────────────────────────────────────────
func _build_pass_ui() -> void:
	_pass_panel = VBoxContainer.new()
	_pass_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pass_panel.custom_minimum_size = Vector2(560, 0)
	_pass_panel.offset_left   = -280
	_pass_panel.offset_right  =  280
	_pass_panel.offset_top    = -200
	_pass_panel.offset_bottom =  200
	_pass_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_pass_panel.add_theme_constant_override("separation", 24)
	add_child(_pass_panel)

	var header := GameManager.make_label("⚔  任務階段", 28, GameManager.COLOR_GOLD)
	_pass_panel.add_child(header)

	var total_lbl := GameManager.make_label(
		"共 %d 人出任務" % GameManager.current_team.size(), 18, Color(0.6, 0.6, 0.6))
	_pass_panel.add_child(total_lbl)

	_pass_label = GameManager.make_label("", 22, GameManager.COLOR_TEXT)
	_pass_label.custom_minimum_size = Vector2(560, 120)
	_pass_panel.add_child(_pass_label)

	_ready_btn = GameManager.make_button("我準備好了，出牌", GameManager.COLOR_PANEL)
	_ready_btn.custom_minimum_size = Vector2(0, 64)
	_ready_btn.pressed.connect(_on_ready)
	_pass_panel.add_child(_ready_btn)

# ── 選牌畫面 ──────────────────────────────────────────────────────────────────
func _build_card_ui() -> void:
	_card_panel = VBoxContainer.new()
	_card_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_card_panel.custom_minimum_size = Vector2(560, 0)
	_card_panel.offset_left   = -280
	_card_panel.offset_right  =  280
	_card_panel.offset_top    = -260
	_card_panel.offset_bottom =  260
	_card_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_panel.add_theme_constant_override("separation", 24)
	_card_panel.visible = false
	add_child(_card_panel)

	var header := GameManager.make_label("選擇任務牌（秘密）", 26, GameManager.COLOR_GOLD)
	_card_panel.add_child(header)

	_member_label = GameManager.make_label("", 20, Color(0.7, 0.7, 0.7))
	_member_label.custom_minimum_size = Vector2(560, 60)
	_card_panel.add_child(_member_label)

	_card_panel.add_child(GameManager.make_separator())

	var hint := GameManager.make_label("正義方請選「任務成功」\n邪惡方可選擇破壞", 16, Color(0.6, 0.6, 0.6))
	_card_panel.add_child(hint)

	_success_btn = GameManager.make_button("✓  任務成功", GameManager.COLOR_GOOD)
	_success_btn.custom_minimum_size = Vector2(0, 80)
	_success_btn.pressed.connect(func(): _play_card(true))
	_card_panel.add_child(_success_btn)

	_fail_btn = GameManager.make_button("✗  任務失敗", GameManager.COLOR_EVIL)
	_fail_btn.custom_minimum_size = Vector2(0, 80)
	_fail_btn.pressed.connect(func(): _play_card(false))
	_card_panel.add_child(_fail_btn)

# ── 結果畫面 ──────────────────────────────────────────────────────────────────
func _build_result_ui() -> void:
	_result_panel = VBoxContainer.new()
	_result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_result_panel.custom_minimum_size = Vector2(580, 0)
	_result_panel.offset_left   = -290
	_result_panel.offset_right  =  290
	_result_panel.offset_top    = -260
	_result_panel.offset_bottom =  260
	_result_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_panel.add_theme_constant_override("separation", 20)
	_result_panel.visible = false
	add_child(_result_panel)

	var header := GameManager.make_label("任務結果", 28, GameManager.COLOR_GOLD)
	_result_panel.add_child(header)

	_result_label = GameManager.make_label("", 48, GameManager.COLOR_TEXT)
	_result_label.custom_minimum_size = Vector2(580, 120)
	_result_panel.add_child(_result_label)

	_result_detail = GameManager.make_label("", 20, Color(0.75, 0.75, 0.75))
	_result_panel.add_child(_result_detail)

	_result_panel.add_child(GameManager.make_separator())

	# 目前比分
	var score_lbl := GameManager.make_label("", 20, GameManager.COLOR_TEXT)
	score_lbl.name = "ScoreLbl"
	_result_panel.add_child(score_lbl)

	_result_panel.add_child(GameManager.make_separator())

	_next_btn = GameManager.make_button("繼續 →", GameManager.COLOR_PANEL)
	_next_btn.custom_minimum_size = Vector2(0, 64)
	_next_btn.pressed.connect(_on_next)
	_result_panel.add_child(_next_btn)

# ── 流程邏輯 ──────────────────────────────────────────────────────────────────
func _show_pass() -> void:
	if _member_step >= GameManager.current_team.size():
		_show_result()
		return
	var player_idx: int    = GameManager.current_team[_member_step]
	var player_name: String = GameManager.players[player_idx]["name"]
	_pass_label.text = "請將手機悄悄交給\n\n%s\n\n（出任務成員 %d / %d）" % [
		player_name, _member_step + 1, GameManager.current_team.size()]
	_pass_panel.visible = true
	_card_panel.visible = false
	_result_panel.visible = false

func _on_ready() -> void:
	var player_idx: int     = GameManager.current_team[_member_step]
	var player_name: String = GameManager.players[player_idx]["name"]
	_member_label.text = "%s 的選擇\n（只有你能看見）" % player_name
	_pass_panel.visible = false
	_card_panel.visible = true

func _play_card(success: bool) -> void:
	if NetworkManager.is_member():
		NetworkManager.send_player_action(NetworkManager.ACTION_MISSION_CARD, { "success": success })
		_card_panel.visible = false
		var waiting := GameManager.make_label("等待任務結果...", 22, Color(0.7, 0.7, 0.7))
		waiting.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		add_child(waiting)
		return
	GameManager.submit_mission_card(success)
	_member_step += 1
	_show_pass()

func _show_result() -> void:
	var result := GameManager.resolve_mission()
	_pass_panel.visible   = false
	_card_panel.visible   = false
	_result_panel.visible = true

	if result["success"]:
		_result_label.text = "✓ 成功！"
		_result_label.add_theme_color_override("font_color", GameManager.COLOR_GOOD)
		_result_detail.text = "任務圓滿達成！\n（全員選擇成功牌）"
		_next_btn.add_theme_stylebox_override("normal", _make_style(GameManager.COLOR_GOOD))
	else:
		_result_label.text = "✗ 失敗！"
		_result_label.add_theme_color_override("font_color", GameManager.COLOR_EVIL)
		_result_detail.text = "任務失敗！\n共有 %d 張失敗牌" % result["fail_count"]
		_next_btn.add_theme_stylebox_override("normal", _make_style(GameManager.COLOR_EVIL))

	# 更新比分
	var score_lbl := _result_panel.get_node("ScoreLbl") as Label
	if score_lbl:
		score_lbl.text = "目前：正義 %d 勝　邪惡 %d 勝" % [
			GameManager.get_good_wins(), GameManager.get_evil_wins()]

	# 設置下一步按鈕文字
	GameManager.advance_round()
	var winner := GameManager.check_winner()
	if winner == "evil":
		_next_btn.text = "邪惡方獲勝！→"
	elif winner == "assassination":
		_next_btn.text = "正義方達成目標！前往刺殺 →"
	else:
		_next_btn.text = "下一回合 →"

func _make_style(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(8)
	s.content_margin_left   = 20
	s.content_margin_right  = 20
	s.content_margin_top    = 14
	s.content_margin_bottom = 14
	return s

func _on_next() -> void:
	var winner := GameManager.check_winner()
	if winner == "evil":
		if NetworkManager.is_host():
			var final_roles: Array = []
			for p in GameManager.players:
				final_roles.append({ "name": p["name"], "role": p["role"], "team": p["team"] })
			NetworkManager.send_game_end("evil", final_roles, -1)
		GameManager.final_winner = "evil"
		get_tree().change_scene_to_file("res://scenes/end_game.tscn")
	elif winner == "assassination":
		get_tree().change_scene_to_file("res://scenes/assassination.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/game_board.tscn")

# Host: collect mission cards from Member devices
func _on_player_action_received(_peer_id: String, action_type: String, data: Dictionary) -> void:
	if action_type != NetworkManager.ACTION_MISSION_CARD:
		return
	var success: bool = data.get("success", true)
	GameManager.submit_mission_card(success)
	_cards_received += 1
	if _cards_received >= GameManager.current_team.size():
		NetworkManager.player_action_received.disconnect(_on_player_action_received)
		_member_step = GameManager.current_team.size()
		_show_result()

# Member: navigate when host broadcasts mission result
func _on_game_state_received(payload: Dictionary) -> void:
	var phase: String = payload.get("phase", "")
	if phase != "mission_result":
		return
	NetworkManager.game_state_received.disconnect(_on_game_state_received)
	# Sync local state
	GameManager.mission_results = payload.get("mission_results", GameManager.mission_results)
	GameManager.current_round   = payload.get("current_round", GameManager.current_round)
	GameManager.current_leader  = payload.get("current_leader", GameManager.current_leader)
	get_tree().change_scene_to_file("res://scenes/member_waiting.tscn")
