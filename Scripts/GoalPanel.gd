class_name GoalPanel
extends PanelContainer

const GOAL_IDS: Array[StringName] = [&"ClubTrack", &"GPTrack", &"BuyNextFormula1", &"BuyNextHypercar", &"EcoTitleSponsor"]

@export var step_label: Label
@export var goal_label: Label
@export var progress_bar: ProgressBar

var _manager: UpgradeManager = null
var _money: int = 0
var _suppressed: bool = false
var _goal: UpgradeData = null
var _step: UpgradeData = null
var _next: UpgradeData = null
var _advised_levels: int = 0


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
	_update_advice()
	visible = _next != null and not _suppressed
	if not visible:
		return
	var cost: int = _next.cost_at(int(_manager.levels[_next]))
	step_label.text = "NEXT: %s  $%d / $%d" % [CarParts.full_name(_next), mini(_money, cost), cost]
	goal_label.text = _reason(cost)
	progress_bar.value = 100.0 * float(_money) / float(maxi(cost, 1))


func _update_advice() -> void:
	if _manager == null:
		return
	var levels_hash: int = _manager.levels.values().hash()
	if levels_hash == _advised_levels:
		return
	_advised_levels = levels_hash
	_goal = _current_goal()
	_step = _next_step(_goal) if _goal != null else null
	_next = BuyAdvisor.next_buy(_step, _manager.levels, _manager.GetUpgrades())


func _reason(cost: int) -> String:
	if _goal == null:
		return "Still in the garage"
	if _next != _step:
		return "Earns more on the way to %s" % CarParts.full_name(_step)
	if _step != _goal:
		return "Leads to %s" % CarParts.full_name(_goal)
	return "Ready to buy in the garage" if _money >= cost else "Save up for it"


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
