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
