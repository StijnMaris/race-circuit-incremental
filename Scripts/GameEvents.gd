@warning_ignore_start("unused_signal")
extends Node


# Upgrades
signal UpgradesMenuButtonPressed
signal UpgradeRequested(upgradeData: UpgradeData)
signal UpgradePurchased(upgradeData: UpgradeData)

# Economy
signal TrySpendMoney(Money : int)
signal MoneyChanged(Money : int)
