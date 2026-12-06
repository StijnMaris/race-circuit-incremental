@warning_ignore_start("unused_signal")
extends Node

# Upgrades
signal UpgradesMenuButtonPressed
signal UpgradeRequested(upgradeData: UpgradeData)
signal UpgradePurchased(upgradeData: UpgradeData)

# Economy
signal TrySpendCurrency(currency : GameEnums.CurrencyType, amount : int, succesCallback: Callable)
signal CurrencyChanged(currency : GameEnums.CurrencyType, amount : int)

# Car
signal IncreaseCarBaseSpeed(amount: float)
signal IncreaseCarSpeedMultipier(amount: float)
signal CarTotalSpeedChanged(amount: float)
signal IncreaseCarAmount(amount: int)
signal IncomePerLapChanged(amount: int)

# Cheats
signal CheatAddCurrency(amount: int)

# Race
signal VehicleMergedFromPit(vehicle: Node2D)
signal LapCompleted(vehicle: Node2D)
signal OvertakeCompleted(passing_vehicle: Node2D, passed_vehicle: Node2D)
signal MistakeOccurred(vehicle: Node2D, mistake_type: GameEnums.MistakeType, corner_zone: GameEnums.CornerZone)
signal VehicleWentOffTrack(vehicle: Node2D)
signal VehicleBumped(vehicle_a: Node2D, vehicle_b: Node2D)
signal VehicleSpun(vehicle: Node2D, is_chain_reaction: bool)
signal VehicleRecovered(vehicle: Node2D)
