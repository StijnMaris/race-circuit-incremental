class_name UpgradeManager extends Node

@export var upgradeDatabase: UpgradeDatabase

var dependents: Dictionary
var levels: Dictionary
var currentIncomePerLap: int = 1
var lapPayBonus: float = 0.0

func _ready() -> void:
	GameEvents.UpgradeRequested.connect(OnUpgradeRequested)
	GameEvents.CheatBuyAllCars.connect(OnCheatBuyAllCars)
	for upgradeData in  upgradeDatabase.upgrades:
		levels[upgradeData] = 0
		
		for prerequisite in upgradeData.prerequisites:
			if not dependents.has(prerequisite):
				dependents[prerequisite] = []
			dependents[prerequisite].append(upgradeData)

func _process(delta: float) -> void:
	pass

func isUnlocked(upgradeData: UpgradeData) -> bool:
	for prerequisite in upgradeData.prerequisites:
		if levels[prerequisite] == 0:
			return false
	
	return true;
	
func OnUpgradeRequested(upgradeData: UpgradeData) -> void:
	if isUnlocked(upgradeData) and int(levels[upgradeData]) < upgradeData.maxLevel:
		var callback: Callable = OnCurrencySpent.bind(upgradeData)
		GameEvents.TrySpendCurrency.emit(GameEnums.CurrencyType.MONEY, upgradeData.cost_at(int(levels[upgradeData])), callback )

func OnCheatBuyAllCars() -> void:
	for upgradeData in upgradeDatabase.upgrades:
		if String(upgradeData.saveID).begins_with("BuyNext"):
			_cheat_buy_with_prerequisites(upgradeData)

func _cheat_buy_with_prerequisites(upgradeData: UpgradeData) -> void:
	for prerequisite in upgradeData.prerequisites:
		_cheat_buy_with_prerequisites(prerequisite)
	if int(levels[upgradeData]) == 0:
		OnUpgradeRequested(upgradeData)

func OnCurrencySpent(wasSuccesfull: bool, upgradeData: UpgradeData) -> void:
	if wasSuccesfull:
		Purchase(upgradeData)

func Purchase(upgradeData: UpgradeData) -> void:
	var oldLevel: int = int(levels[upgradeData])
	levels[upgradeData] = min(oldLevel + 1, upgradeData.maxLevel)
	var levelDelta: int = int(levels[upgradeData]) - oldLevel
	GameEvents.UpgradePurchased.emit(upgradeData)
	
	for upgradeEffect in upgradeData.effects:
		var effectValue: float = upgradeEffect.valuePerLevel * levelDelta
		ApplyEffect(upgradeEffect, effectValue)

func export_levels() -> Dictionary:
	var saved: Dictionary = {}
	for upgradeData in upgradeDatabase.upgrades:
		if int(levels[upgradeData]) > 0:
			saved[String(upgradeData.saveID)] = int(levels[upgradeData])
	return saved

func restore_levels(saved: Dictionary) -> void:
	var unknown: Dictionary = saved.duplicate()
	for upgradeData in upgradeDatabase.upgrades:
		var save_id := String(upgradeData.saveID)
		if not saved.has(save_id):
			continue
		unknown.erase(save_id)
		levels[upgradeData] = clampi(int(saved[save_id]), 0, upgradeData.maxLevel)
		for level in int(levels[upgradeData]):
			for upgradeEffect in upgradeData.effects:
				ApplyEffect(upgradeEffect, upgradeEffect.valuePerLevel)
	for save_id in unknown:
		push_warning("UpgradeManager.restore_levels: unknown upgrade '%s' in save - skipped." % save_id)

func bought_kart_count() -> int:
	var count: int = 0
	for upgradeData in upgradeDatabase.upgrades:
		for upgradeEffect in upgradeData.effects:
			if upgradeEffect.attributeType == GameEnums.AttributeType.CAR_AMOUNT:
				count += int(upgradeEffect.valuePerLevel) * int(levels[upgradeData])
	return count

func ApplyEffect(upgradeEffect: UpgradeEffect, effectValue: float) -> void:
	var isTargeted: bool = upgradeEffect.targetClassId != &""
	var isPercentStyle: bool = upgradeEffect.operationType != GameEnums.OperationType.FLAT_ADD
	if upgradeEffect.attributeType == GameEnums.AttributeType.CAR_AMOUNT:
		if isTargeted:
			GameEvents.IncreaseCarAmountForClass.emit(int(effectValue), upgradeEffect.targetClassId)
		else:
			GameEvents.IncreaseCarAmount.emit(int(effectValue))
	elif upgradeEffect.attributeType == GameEnums.AttributeType.CAR_SPEED:
		if upgradeEffect.operationType == GameEnums.OperationType.FLAT_ADD:
			if isTargeted:
				push_warning("UpgradeManager.ApplyEffect: CAR_SPEED effect '%s' targets class '%s' with FLAT_ADD, which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
			else:
				GameEvents.IncreaseCarBaseSpeed.emit(effectValue)
		elif isTargeted:
			GameEvents.IncreaseClassSpeedMultiplier.emit(_effect_fraction(upgradeEffect), upgradeEffect.targetClassId)
		else:
			GameEvents.IncreaseCarSpeedMultipier.emit(_effect_fraction(upgradeEffect))
	elif upgradeEffect.attributeType == GameEnums.AttributeType.CAR_ACCELERATION:
		if isTargeted and isPercentStyle:
			GameEvents.IncreaseClassAccelerationMultiplier.emit(_effect_fraction(upgradeEffect), upgradeEffect.targetClassId)
		elif isTargeted:
			push_warning("UpgradeManager.ApplyEffect: CAR_ACCELERATION effect '%s' targets class '%s' with FLAT_ADD, which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			push_warning("UpgradeManager.ApplyEffect: CAR_ACCELERATION effect '%s' has no target class and no global signal exists - effect ignored." % upgradeEffect.resource_path)
	elif upgradeEffect.attributeType == GameEnums.AttributeType.CAR_BRAKING:
		if isTargeted and isPercentStyle:
			GameEvents.IncreaseClassBrakingMultiplier.emit(_effect_fraction(upgradeEffect), upgradeEffect.targetClassId)
		elif isTargeted:
			push_warning("UpgradeManager.ApplyEffect: CAR_BRAKING effect '%s' targets class '%s' with FLAT_ADD, which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			push_warning("UpgradeManager.ApplyEffect: CAR_BRAKING effect '%s' has no target class and no global signal exists - effect ignored." % upgradeEffect.resource_path)
	elif upgradeEffect.attributeType == GameEnums.AttributeType.CAR_GRIP:
		if isTargeted and isPercentStyle:
			GameEvents.IncreaseClassGripMultiplier.emit(_effect_fraction(upgradeEffect), upgradeEffect.targetClassId)
		elif isTargeted:
			push_warning("UpgradeManager.ApplyEffect: CAR_GRIP effect '%s' targets class '%s' with FLAT_ADD, which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			push_warning("UpgradeManager.ApplyEffect: CAR_GRIP effect '%s' has no target class and no global signal exists - effect ignored." % upgradeEffect.resource_path)
	elif upgradeEffect.attributeType == GameEnums.AttributeType.CAR_TYRE_LIFE:
		if isTargeted and isPercentStyle:
			GameEvents.IncreaseClassTyreLife.emit(_effect_fraction(upgradeEffect), upgradeEffect.targetClassId)
		elif isTargeted:
			push_warning("UpgradeManager.ApplyEffect: CAR_TYRE_LIFE effect '%s' targets class '%s' with FLAT_ADD, which is not supported - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			push_warning("UpgradeManager.ApplyEffect: CAR_TYRE_LIFE effect '%s' has no target class and no global signal exists - effect ignored." % upgradeEffect.resource_path)
	elif upgradeEffect.attributeType == GameEnums.AttributeType.CAR_FUEL_RANGE:
		if isTargeted and isPercentStyle:
			GameEvents.IncreaseClassFuelRange.emit(_effect_fraction(upgradeEffect), upgradeEffect.targetClassId)
		elif isTargeted:
			push_warning("UpgradeManager.ApplyEffect: CAR_FUEL_RANGE effect '%s' targets class '%s' with FLAT_ADD, which is not supported - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			push_warning("UpgradeManager.ApplyEffect: CAR_FUEL_RANGE effect '%s' has no target class and no global signal exists - effect ignored." % upgradeEffect.resource_path)
	elif upgradeEffect.attributeType == GameEnums.AttributeType.INCOME_PER_LAP:
		currentIncomePerLap += int(effectValue)
		GameEvents.IncomePerLapChanged.emit(currentIncomePerLap)
	elif upgradeEffect.attributeType == GameEnums.AttributeType.PIT_FUEL_BAYS:
		if isTargeted:
			push_warning("UpgradeManager.ApplyEffect: PIT_FUEL_BAYS effect '%s' targets class '%s', which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			GameEvents.PitBaysAdded.emit(RaceSimulator.PIT_SERVICE_FUEL, int(effectValue))
	elif upgradeEffect.attributeType == GameEnums.AttributeType.PIT_TYRE_BAYS:
		if isTargeted:
			push_warning("UpgradeManager.ApplyEffect: PIT_TYRE_BAYS effect '%s' targets class '%s', which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			GameEvents.PitBaysAdded.emit(RaceSimulator.PIT_SERVICE_TYRES, int(effectValue))
	elif upgradeEffect.attributeType == GameEnums.AttributeType.PIT_MULTI_BAYS:
		if isTargeted:
			push_warning("UpgradeManager.ApplyEffect: PIT_MULTI_BAYS effect '%s' targets class '%s', which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			GameEvents.PitMultiBaysAdded.emit(int(effectValue))
	elif upgradeEffect.attributeType == GameEnums.AttributeType.PIT_FUEL_SERVICE_TIME:
		if isTargeted:
			push_warning("UpgradeManager.ApplyEffect: PIT_FUEL_SERVICE_TIME effect '%s' targets class '%s', which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			GameEvents.PitServiceTimeMultiplied.emit(RaceSimulator.PIT_SERVICE_FUEL, 1.0 + _effect_fraction(upgradeEffect))
	elif upgradeEffect.attributeType == GameEnums.AttributeType.PIT_TYRE_SERVICE_TIME:
		if isTargeted:
			push_warning("UpgradeManager.ApplyEffect: PIT_TYRE_SERVICE_TIME effect '%s' targets class '%s', which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			GameEvents.PitServiceTimeMultiplied.emit(RaceSimulator.PIT_SERVICE_TYRES, 1.0 + _effect_fraction(upgradeEffect))
	elif upgradeEffect.attributeType == GameEnums.AttributeType.FIELD_CAPACITY:
		if isTargeted:
			push_warning("UpgradeManager.ApplyEffect: FIELD_CAPACITY effect '%s' targets class '%s', which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			GameEvents.IncreaseFieldCapacity.emit(int(effectValue))
	elif upgradeEffect.attributeType == GameEnums.AttributeType.CLUB_TRACK:
		GameEvents.ClubTrackUnlocked.emit()
	elif upgradeEffect.attributeType == GameEnums.AttributeType.GP_TRACK:
		GameEvents.GpTrackUnlocked.emit()
	elif upgradeEffect.attributeType >= GameEnums.AttributeType.LAP_PAY:
		var amount: float = effectValue / 100.0 if isPercentStyle else effectValue
		if upgradeEffect.attributeType == GameEnums.AttributeType.LAP_PAY:
			lapPayBonus += amount
		GameEvents.IncomeUpgraded.emit(upgradeEffect.attributeType, amount)
	elif upgradeEffect.attributeType >= GameEnums.AttributeType.DRIVER_CONSISTENCY:
		if isTargeted:
			push_warning("UpgradeManager.ApplyEffect: driver effect '%s' targets class '%s', which is only supported globally - effect ignored." % [upgradeEffect.resource_path, upgradeEffect.targetClassId])
		else:
			GameEvents.DriverTrained.emit(upgradeEffect.attributeType, effectValue / 100.0 if isPercentStyle else effectValue)

func _effect_fraction(upgradeEffect: UpgradeEffect) -> float:
	match upgradeEffect.operationType:
		GameEnums.OperationType.PERCENT_ADD:
			return upgradeEffect.valuePerLevel / 100.0
		GameEnums.OperationType.MULTIPLIER:
			return upgradeEffect.valuePerLevel
		_:
			return 0.0

func lap_pay_factor() -> float:
	return float(currentIncomePerLap) * (1.0 + lapPayBonus)

func GetUpgrades() -> Array[UpgradeData]:
	return upgradeDatabase.upgrades
