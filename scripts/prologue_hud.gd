extends CanvasLayer

signal modal_changed(open: bool)
signal inventory_requested
signal journal_requested
signal restart_requested

@onready var shade: ColorRect = $Screen/Shade
@onready var panel: PanelContainer = $Screen/Dialog
@onready var title_label: Label = $Screen/Dialog/Margin/Column/Title
@onready var body_label: RichTextLabel = $Screen/Dialog/Margin/Column/Body
@onready var tabs: HBoxContainer = $Screen/Dialog/Margin/Column/Tabs
@onready var primary: Button = $Screen/Dialog/Margin/Column/Actions/Primary
@onready var secondary: Button = $Screen/Dialog/Margin/Column/Actions/Secondary
@onready var prompt: Label = $Screen/Prompt
@onready var toast: Label = $Screen/Toast
@onready var inventory_button: Button = $Screen/Header/Column/Row/Inventory
@onready var journal_button: Button = $Screen/Header/Column/Row/Journal
@onready var objective: Label = $Screen/Header/Column/Objective
@onready var inventory_panel = $Screen/Dialog/Margin/Column/InventoryPanel
var panel_mode := ""
var active_action := Callable()
var state: RefCounted
var location_id := "camp"
var toast_remaining := 0.0

func _ready() -> void:
	primary.pressed.connect(_accept)
	secondary.pressed.connect(close_modal)
	inventory_button.pressed.connect(func(): inventory_requested.emit())
	journal_button.pressed.connect(func(): journal_requested.emit())
	$Screen/Header/Column/Row/Restart.pressed.connect(func(): restart_requested.emit())
	$Screen/Dialog/Margin/Column/Tabs/Missions.pressed.connect(func(): _journal_page(0))
	$Screen/Dialog/Margin/Column/Tabs/Thoughts.pressed.connect(func(): _journal_page(1))
	$Screen/Dialog/Margin/Column/Tabs/Characters.pressed.connect(func(): _journal_page(2))
	close_modal()
	inventory_panel.changed.connect(func():
		body_label.text = state.inventory_text()
		refresh(state))

func _process(delta: float) -> void:
	if toast.visible:
		toast_remaining -= delta
		if toast_remaining <= 0.0: toast.hide()

func refresh(new_state: RefCounted) -> void:
	state = new_state
	inventory_button.visible = state.has_backpack
	journal_button.visible = state.has_diary
	objective.text = "Продолжить путь по штольне" if location_id == "tunnel" else ("Осмотреть лагерь: выполнено" if state.camp_complete() else "Осмотреть лагерь")

func show_toast(text: String) -> void:
	toast.text = text
	toast_remaining = 4.5
	toast.show()

func show_message(title: String, body: String, accept_label := "Продолжить", action := Callable(), reject_label := "") -> void:
	panel_mode = "message"
	inventory_panel.hide()
	body_label.custom_minimum_size.y = 190.0
	body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.offset_top = -280.0
	panel.offset_bottom = 280.0
	title_label.text = title
	body_label.text = body
	primary.text = accept_label
	secondary.text = reject_label
	secondary.visible = not reject_label.is_empty()
	active_action = action
	tabs.hide()
	toast.hide()
	prompt.hide()
	shade.show()
	panel.show()
	modal_changed.emit(true)
	primary.grab_focus()

func close_modal() -> void:
	panel.hide()
	shade.hide()
	panel_mode = ""
	active_action = Callable()
	modal_changed.emit(false)

func _accept() -> void:
	var action := active_action
	close_modal()
	if action.is_valid():
		action.call()

func show_inventory() -> void:
	show_message("Рюкзак авантюриста", state.inventory_text(), "Закрыть")
	panel_mode = "inventory"
	panel.offset_top = -370.0
	panel.offset_bottom = 370.0
	body_label.custom_minimum_size.y = 85.0
	body_label.size_flags_vertical = Control.SIZE_FILL
	inventory_panel.show()
	inventory_panel.setup(state)

func show_journal() -> void:
	show_message("Мой дневник", "", "Закрыть")
	panel_mode = "journal"
	tabs.show()
	_journal_page(0)

func _journal_page(index: int) -> void:
	var pages := [state.mission_text(), state.thoughts_text(), "Знакомства\n\nЗдесь пока нет записей о встреченных персонажах."]
	body_label.text = pages[index]
	var buttons := tabs.get_children()
	for i in buttons.size():
		buttons[i].button_pressed = i == index

