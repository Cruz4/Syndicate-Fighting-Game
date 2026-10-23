extends CanvasLayer

var _apartment: Node = null
var _phone_open := false
var _chat_open := true
var _shop_open := false
var _pending_knock_id := ""
var _coins := 500
var _user_key := "guest"

@onready var _door_label: Label = $Margin/VBox/DoorRow/DoorLabel
@onready var _coins_label: Label = $Margin/VBox/DoorRow/CoinsLabel
@onready var _toast_label: Label = $Margin/VBox/Toast
@onready var _phone_panel: PanelContainer = $PhonePanel
@onready var _chat_panel: PanelContainer = $ChatPanel
@onready var _shop_panel: PanelContainer = $ShopPanel
@onready var _shop_list: VBoxContainer = $ShopPanel/VBox/ShopList
@onready var _chat_log: RichTextLabel = $ChatPanel/VBox/ChatLog
@onready var _chat_input: LineEdit = $ChatPanel/VBox/ChatInput
@onready var _knock_banner: PanelContainer = $KnockBanner
@onready var _knock_label: Label = $KnockBanner/VBox/KnockLabel

func setup(apartment: Node) -> void:
	_apartment = apartment
	_toast_label.text = ""
	_phone_panel.visible = false
	_shop_panel.visible = false
	_knock_banner.visible = false
	_chat_input.text_submitted.connect(_on_chat_submitted)
	set_door(apartment.door_mode() if apartment.has_method("door_mode") else "open")
	add_system("T chat · K knock · L door · P phone · S shop")
	if NetworkClient.you is Dictionary and not NetworkClient.you.is_empty():
		set_wallet(int(NetworkClient.you.get("coins", 500)), String(NetworkClient.you.get("userKey", "guest")))
	else:
		_refresh_wallet_http()

func set_wallet(coins: int, user_key: String = "") -> void:
	_coins = coins
	if not user_key.is_empty():
		_user_key = user_key
	_coins_label.text = "Coins: %d" % _coins

func set_door(mode: String) -> void:
	_door_label.text = "Door: %s (L to cycle)" % mode.capitalize()

func toast(msg: String) -> void:
	_toast_label.text = msg

func toggle_phone() -> void:
	_phone_open = not _phone_open
	_phone_panel.visible = _phone_open

func toggle_shop() -> void:
	_shop_open = not _shop_open
	_shop_panel.visible = _shop_open
	if _shop_open:
		_refresh_shop()

func toggle_chat() -> void:
	_chat_open = not _chat_open
	_chat_panel.visible = _chat_open

func is_chat_focused() -> bool:
	return _chat_input.has_focus()

func add_chat(from_name: String, text: String) -> void:
	_chat_log.append_text("[color=#9fd4ff]%s:[/color] %s\n" % [from_name, text])

func add_system(text: String) -> void:
	_chat_log.append_text("[color=#888]%s[/color]\n" % text)

func show_knock(knock_id: String, from_name: String) -> void:
	_pending_knock_id = knock_id
	_knock_label.text = "%s is at the door" % from_name
	_knock_banner.visible = true
	toast("Visitor knock — accept or deny")

func _refresh_wallet_http() -> void:
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(_r, code, _h, body):
		http.queue_free()
		if code != 200:
			return
		var data = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary:
			set_wallet(int(data.get("coins", _coins)))
	)
	http.request("%s/v1/wallet?user=%s" % [GameConfig.GAME_HTTP, _user_key.uri_encode()])

func _refresh_shop() -> void:
	for c in _shop_list.get_children():
		c.queue_free()
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(_r, code, _h, body):
		http.queue_free()
		if code != 200:
			add_system("Shop offline — start game server")
			return
		var data = JSON.parse_string(body.get_string_from_utf8())
		if not data is Dictionary:
			return
		for item in data.get("items", []):
			if item is Dictionary:
				_add_shop_row(item)
	)
	http.request("%s/v1/shop/catalog" % GameConfig.GAME_HTTP)

func _add_shop_row(item: Dictionary) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	var price := int(item.get("price", 0))
	var price_txt := "FREE" if price == 0 else "%d coins" % price
	label.text = "%s — %s" % [String(item.get("name", "?")), price_txt]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var buy := Button.new()
	buy.text = "Buy"
	var sku := String(item.get("sku", ""))
	buy.pressed.connect(func(): _buy(sku))
	row.add_child(label)
	row.add_child(buy)
	_shop_list.add_child(row)

func _buy(sku: String) -> void:
	var http := HTTPRequest.new()
	add_child(http)
	var payload := JSON.stringify({"sku": sku, "userKey": _user_key, "name": GameConfig.display_name})
	var headers := PackedStringArray(["Content-Type: application/json"])
	http.request_completed.connect(func(_r, code, _h, body):
		http.queue_free()
		var data = JSON.parse_string(body.get_string_from_utf8())
		if code == 200 and data is Dictionary:
			set_wallet(int(data.get("coins", _coins)))
			toast("Purchased %s" % String(data.get("item", {}).get("name", sku)))
			add_system("Shop: bought %s" % sku)
		elif data is Dictionary:
			toast(String(data.get("error", "Purchase failed")))
		else:
			toast("Purchase failed (%d)" % code)
	)
	http.request("%s/v1/shop/buy" % GameConfig.GAME_HTTP, headers, HTTPClient.METHOD_POST, payload)

func _on_chat_submitted(text: String) -> void:
	var msg := text.strip_edges()
	_chat_input.clear()
	if msg.is_empty():
		return
	if NetworkClient.online:
		NetworkClient.send_chat(msg)
	else:
		add_chat("You", msg)

func _on_open_akasheet_pressed() -> void:
	OS.shell_open(GameConfig.AKASHEET_URL)
	toast("Opened AKAsheet in browser (WebView embed: Phase 4)")

func _on_close_phone_pressed() -> void:
	toggle_phone()

func _on_close_shop_pressed() -> void:
	toggle_shop()

func _on_knock_accept_pressed() -> void:
	if _pending_knock_id.is_empty():
		return
	NetworkClient.respond_knock(_pending_knock_id, true)
	_pending_knock_id = ""
	_knock_banner.visible = false

func _on_knock_deny_pressed() -> void:
	if _pending_knock_id.is_empty():
		return
	NetworkClient.respond_knock(_pending_knock_id, false)
	_pending_knock_id = ""
	_knock_banner.visible = false
