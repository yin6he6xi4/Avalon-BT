extends Control

# ── Phase 1: 每位玩家私下查看角色 ──────────────────────────────────────────
# ── Phase 2: 身份辨識儀式 ─────────────────────────────────────────────────

var _step: int = 0
var _ceremony_step: int = 0
var _ceremony_lines: Array = []
var _tts_lines:      Array = []   # TTS 版本台詞（句號分隔，無換行）

# TTS
var _tts_voice_id: String = ""
var _tts_enabled:  bool   = true

# Network (Member mode)
var _my_player_index: int = -1

# UI 節點 (Phase 1)
var _pass_panel:   Control
var _pass_label:   Label
var _reveal_btn:   Button
var _role_panel:   Control
var _role_label:   Label
var _role_team:    Label
var _role_info:    Label
var _confirm_btn:  Button

# UI 節點 (Phase 2)
var _ceremony_panel: Control
var _ceremony_label: Label
var _next_btn:       Button
var _mute_btn:       Button

func _ready() -> void:
	GameManager.make_bg(self)
	_build_pass_ui()
	_build_role_ui()
	_build_ceremony_ui()
	_build_ceremony_script()
	_init_tts()

	if NetworkManager.is_member():
		# Member: wait for role assignment from host, then show role directly
		NetworkManager.role_assignment_received.connect(_on_role_assignment_received)
		_pass_panel.visible     = false
		_role_panel.visible     = false
		_ceremony_panel.visible = false
		var waiting_lbl := GameManager.make_label("等待主持人分配角色...", 22, Color(0.7, 0.7, 0.7))
		waiting_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		add_child(waiting_lbl)
	else:
		_show_pass_screen()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if DisplayServer.tts_is_speaking():
			DisplayServer.tts_stop()

# ── 建立 Phase 1 UI ──────────────────────────────────────────────────────────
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

	var header := GameManager.make_label("⚔  角色發放", 28, GameManager.COLOR_GOLD)
	_pass_panel.add_child(header)

	_pass_label = GameManager.make_label("", 24, GameManager.COLOR_TEXT)
	_pass_label.custom_minimum_size = Vector2(560, 80)
	_pass_panel.add_child(_pass_label)

	_reveal_btn = GameManager.make_button("點擊查看我的角色", GameManager.COLOR_GOOD)
	_reveal_btn.custom_minimum_size = Vector2(0, 64)
	_reveal_btn.pressed.connect(_on_reveal)
	_pass_panel.add_child(_reveal_btn)

func _build_role_ui() -> void:
	_role_panel = PanelContainer.new()
	_role_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_role_panel.custom_minimum_size = Vector2(560, 400)
	_role_panel.offset_left   = -280
	_role_panel.offset_right  =  280
	_role_panel.offset_top    = -220
	_role_panel.offset_bottom =  220
	_role_panel.visible = false
	add_child(_role_panel)

	var style := StyleBoxFlat.new()
	style.bg_color = GameManager.COLOR_DARK
	style.set_corner_radius_all(16)
	style.content_margin_left   = 32
	style.content_margin_right  = 32
	style.content_margin_top    = 32
	style.content_margin_bottom = 32
	_role_panel.add_theme_stylebox_override("panel", style)

	var inner := VBoxContainer.new()
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.add_theme_constant_override("separation", 20)
	_role_panel.add_child(inner)

	var secret := GameManager.make_label("🔒  你的秘密角色", 18, Color(0.6, 0.6, 0.6))
	inner.add_child(secret)

	_role_label = GameManager.make_label("", 42, GameManager.COLOR_GOLD)
	inner.add_child(_role_label)

	_role_team = GameManager.make_label("", 22, GameManager.COLOR_TEXT)
	inner.add_child(_role_team)

	inner.add_child(GameManager.make_separator())

	_role_info = GameManager.make_label("", 18, Color(0.8, 0.8, 0.8))
	inner.add_child(_role_info)

	inner.add_child(GameManager.make_separator())

	_confirm_btn = GameManager.make_button("明白了，傳給下一位", GameManager.COLOR_PANEL)
	_confirm_btn.custom_minimum_size = Vector2(0, 56)
	_confirm_btn.pressed.connect(_on_confirm)
	inner.add_child(_confirm_btn)

# ── 建立 Phase 2 UI ──────────────────────────────────────────────────────────
func _build_ceremony_ui() -> void:
	_ceremony_panel = VBoxContainer.new()
	_ceremony_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_ceremony_panel.custom_minimum_size = Vector2(600, 0)
	_ceremony_panel.offset_left   = -300
	_ceremony_panel.offset_right  =  300
	_ceremony_panel.offset_top    = -280
	_ceremony_panel.offset_bottom =  280
	_ceremony_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_ceremony_panel.add_theme_constant_override("separation", 28)
	_ceremony_panel.visible = false
	add_child(_ceremony_panel)

	var header := GameManager.make_label("🌙  身份辨識儀式", 28, GameManager.COLOR_GOLD)
	_ceremony_panel.add_child(header)

	var sub := GameManager.make_label("請主持人照以下指示操作", 17, Color(0.6, 0.6, 0.6))
	_ceremony_panel.add_child(sub)

	_ceremony_panel.add_child(GameManager.make_separator())

	_ceremony_label = GameManager.make_label("", 22, GameManager.COLOR_TEXT)
	_ceremony_label.custom_minimum_size = Vector2(600, 200)
	_ceremony_panel.add_child(_ceremony_label)

	_ceremony_panel.add_child(GameManager.make_separator())

	_next_btn = GameManager.make_button("下一步 →", GameManager.COLOR_PANEL)
	_next_btn.custom_minimum_size = Vector2(0, 60)
	_next_btn.pressed.connect(_on_ceremony_next)
	_ceremony_panel.add_child(_next_btn)

	_mute_btn = GameManager.make_button("🔊 語音開啟", GameManager.COLOR_PANEL)
	_mute_btn.custom_minimum_size = Vector2(0, 44)
	_mute_btn.toggle_mode = true
	_mute_btn.add_theme_font_size_override("font_size", 15)
	_mute_btn.toggled.connect(_on_mute_toggled)
	_ceremony_panel.add_child(_mute_btn)

# ── 儀式台詞腳本（依角色組合動態生成）──────────────────────────────────────
func _build_ceremony_script() -> void:
	var has_percival := GameManager.has_role("percival")
	var has_morgana  := GameManager.has_role("morgana")

	# 顯示用（含換行）
	_ceremony_lines = [
		"請所有玩家\n閉上眼睛",
		"除奧伯倫之外\n所有壞人請睜開眼睛\n確認彼此身份\n（邪惡方互相認識）",
		"壞人請閉上眼睛\n\n除莫德雷德與奧伯倫以外\n所有壞人請豎起拇指",
		"梅林請睜開眼睛\n看清楚豎起拇指的玩家\n（那些是你的敵人）",
		"梅林請閉上眼睛\n壞人請收起拇指",
	]
	# TTS 朗讀用（標點斷句，無換行）
	_tts_lines = [
		"請所有玩家，閉上眼睛。",
		"除奧伯倫之外，所有壞人請睜開眼睛，確認彼此身份。",
		"壞人請閉上眼睛。除莫德雷德與奧伯倫以外，所有壞人請豎起拇指。",
		"梅林請睜開眼睛，看清楚豎起拇指的玩家，那些是你的敵人。",
		"梅林請閉上眼睛，壞人請收起拇指。",
	]

	if has_percival:
		var who_display := "梅林"
		var who_tts     := "梅林"
		if has_morgana:
			who_display += "與莫甘娜"
			who_tts     += "與莫甘娜"
		_ceremony_lines.append("%s\n請豎起拇指" % who_display)
		_ceremony_lines.append("派西維爾請睜開眼睛\n注意哪些人豎起拇指\n（其中一位是梅林）")
		_ceremony_lines.append("派西維爾請閉上眼睛\n拇指請收起")
		_tts_lines.append("%s請豎起拇指。" % who_tts)
		_tts_lines.append("派西維爾請睜開眼睛，注意哪些人豎起拇指，其中一位是梅林。")
		_tts_lines.append("派西維爾請閉上眼睛，拇指請收起。")

	_ceremony_lines.append("3…  2…  1…\n\n所有人請睜開眼睛\n\n遊戲開始！")
	_tts_lines.append("三，二，一。所有人請睜開眼睛。遊戲開始！")

# ── Phase 1 邏輯 ─────────────────────────────────────────────────────────────
func _show_pass_screen() -> void:
	if _step >= GameManager.player_count:
		_start_ceremony()
		return
	var name: String = GameManager.players[_step]["name"]
	_pass_label.text = "請將手機交給\n\n%s\n\n準備好後點擊下方按鈕" % name
	_pass_panel.visible = true
	_role_panel.visible = false

func _on_reveal() -> void:
	var p:    Dictionary = GameManager.players[_step]
	var role: String     = p["role"]
	var data: Dictionary = GameManager.ROLES[role]
	_role_label.text = data["name_zh"]
	var is_good: bool = (data["team"] as String) == "good"
	_role_team.text  = "正義方  ✦  藍隊" if is_good else "邪惡方  ✦  紅隊"
	_role_team.add_theme_color_override("font_color",
		GameManager.COLOR_GOOD if is_good else GameManager.COLOR_EVIL)
	_role_info.text  = data["info"]
	_pass_panel.visible = false
	_role_panel.visible = true

func _on_confirm() -> void:
	if NetworkManager.is_member():
		# Member: send ready to host then wait
		NetworkManager.send_member_ready(_my_player_index)
		get_tree().change_scene_to_file("res://scenes/member_waiting.tscn")
		return
	_step += 1
	_show_pass_screen()

func _on_role_assignment_received(payload: Dictionary) -> void:
	_my_player_index = payload.get("player_index", 0)
	var role: String     = payload.get("role", "")
	var team: String     = payload.get("team", "good")
	var data: Dictionary = GameManager.ROLES.get(role, {})

	# Update Member's local GameManager player record
	if _my_player_index < GameManager.players.size():
		GameManager.players[_my_player_index]["role"] = role
		GameManager.players[_my_player_index]["team"] = team

	_role_label.text = data.get("name_zh", role)
	var is_good: bool = team == "good"
	_role_team.text  = "正義方  ✦  藍隊" if is_good else "邪惡方  ✦  紅隊"
	_role_team.add_theme_color_override("font_color",
		GameManager.COLOR_GOOD if is_good else GameManager.COLOR_EVIL)
	_role_info.text  = data.get("info", "")
	_confirm_btn.text = "明白了"

	_pass_panel.visible     = false
	_role_panel.visible     = true
	_ceremony_panel.visible = false

# ── Phase 2 邏輯 ─────────────────────────────────────────────────────────────
func _start_ceremony() -> void:
	_pass_panel.visible = false
	_role_panel.visible = false
	_ceremony_panel.visible = true
	_ceremony_step = 0
	_show_ceremony_line()

func _show_ceremony_line() -> void:
	if _ceremony_step >= _ceremony_lines.size():
		if DisplayServer.tts_is_speaking():
			DisplayServer.tts_stop()
		get_tree().change_scene_to_file("res://scenes/game_board.tscn")
		return
	_ceremony_label.text = _ceremony_lines[_ceremony_step]
	var is_last := (_ceremony_step == _ceremony_lines.size() - 1)
	_next_btn.text = "進入遊戲 ✓" if is_last else "下一步 →"
	if is_last:
		_next_btn.add_theme_stylebox_override("normal", _make_good_style())
	# 自動語音朗讀
	if _ceremony_step < _tts_lines.size():
		_tts_speak(_tts_lines[_ceremony_step])

func _make_good_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = GameManager.COLOR_GOOD
	s.set_corner_radius_all(8)
	s.content_margin_left   = 20
	s.content_margin_right  = 20
	s.content_margin_top    = 14
	s.content_margin_bottom = 14
	return s

func _on_ceremony_next() -> void:
	if DisplayServer.tts_is_speaking():
		DisplayServer.tts_stop()
	_ceremony_step += 1
	_show_ceremony_line()

# ── TTS ──────────────────────────────────────────────────────────────────────
func _init_tts() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		_tts_enabled = false
		return
	# 優先找中文語音，找不到就用第一個可用語音
	var zh_voices := DisplayServer.tts_get_voices_for_language("zh")
	if not zh_voices.is_empty():
		_tts_voice_id = zh_voices[0]
	else:
		var all_voices := DisplayServer.tts_get_voices()
		if not all_voices.is_empty():
			_tts_voice_id = (all_voices[0] as Dictionary).get("id", "") as String
		else:
			_tts_enabled = false

func _tts_speak(text: String) -> void:
	if not _tts_enabled or _tts_voice_id.is_empty():
		return
	if DisplayServer.tts_is_speaking():
		DisplayServer.tts_stop()
	# volume=80, pitch=1.0, rate=0.85 (略慢，清晰易懂)
	DisplayServer.tts_speak(text, _tts_voice_id, 80, 1.0, 0.85, 0, true)

func _on_mute_toggled(muted: bool) -> void:
	_tts_enabled = not muted
	_mute_btn.text = "🔇 語音關閉" if muted else "🔊 語音開啟"
	if muted and DisplayServer.tts_is_speaking():
		DisplayServer.tts_stop()
