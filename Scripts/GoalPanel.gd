class_name GoalPanel
extends PanelContainer

const GOAL_IDS: Array[StringName] = [&"ClubTrack", &"GPTrack", &"BuyNextFormula1", &"BuyNextHypercar", &"EcoTitleSponsor"]

@export var step_label: Label
@export var goal_label: Label
@export var progress_bar: ProgressBar

var _manager: UpgradeManager = null
var _money: int = 0
var _suppressed: bool = false


func _ready() -> void:
	visible = false
	GameEvents.CurrencyChanged.connect(_on_currency_changed)
	GameEvents.UpgradePurchased.connect(_on_upgrade_purchased)
	_find_manager.call_deferred()


func set_suppressed(value: bool) -> void:
	_suppressed = value
	_refresh()


func _find_manager() -> void:
	var menu: Node = get_node_or_null("../../UpgradesMenu")
	if menu != null:
		_manager = menu.get("upgradeManagerNode") as UpgradeManager
	_refresh()


func _on_currency_changed(amount: int) -> void:
	_money = amount
	_refresh()


func _on_upgrade_purchased(_upgrade: UpgradeData) -> void:
	_refresh()


func _refresh() -> void:
	var goal: UpgradeData = _current_goal()
	visible = goal != null and not _suppressed
	if not visible:
		return
	var step: UpgradeData = _next_step(goal)
	var cost: int = step.cost_at(0)
	step_label.text = "NEXT: %s  $%d / $%d" % [_short_name(step), mini(_money, cost), cost]
	goal_label.text = "Leads to %s" % _short_name(goal) if step != goal else "Ready to buy in the garage" if _money >= cost else "Save up for it"
	progress_bar.value = 100.0 * float(_money) / float(maxi(cost, 1))


func _current_goal() -> UpgradeData:
	if _manager == null:
		return null
	for goal_id in GOAL_IDS:
		for upgrade in _manager.GetUpgrades():
			if upgrade.saveID == goal_id and int(_manager.levels[upgrade]) == 0:
				return upgrade
	return null


func _next_step(upgrade: UpgradeData) -> UpgradeData:
	for prerequisite in upgrade.prerequisites:
		if int(_manager.levels[prerequisite]) == 0:
			return _next_step(prerequisite)
	return upgrade


func _short_name(upgrade: UpgradeData) -> String:
	return upgrade.displayName.trim_prefix("Buy ")
