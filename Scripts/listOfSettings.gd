extends VBoxContainer

@onready var estimate_elo_setts: CheckBox = %EstimateEloSetts
@onready var number_of_teams_setts: OptionButton = %NumberOfTeamsSetts
@onready var balance_alg_setts: OptionButton = %BalanceAlgSetts
@onready var more_info_setts: CheckBox = %MoreInfoSetts
@onready var lobby_players_list: VBoxContainer = %LobbyPlayersList
@onready var check_players_list: VBoxContainer = %RealPlayersList
@onready var balancer: Button = %BalanceButton
@onready var short_names_label: Label = $ShortNamesLabel
@onready var short_names_setts: HSlider = %ShortNamesSetts

# after several settings changed at once
func refreshAll():
	showShortNamesLevel()
	if Storage.OPENED_LOBBY:
		lobby_players_list.refreshAllNames()
		check_players_list.refreshAllNames()
		lobby_players_list.refreshAllElo()
		balancer.startBalancing()
	else:
		balancer.main.removeTeamDisplay()

func _on_desired_teams_item_selected(_index):
	balancer.startBalancing()

func _on_balance_type_item_selected(_index):
	balancer.startBalancing()

func _on_estimate_elo_setts_toggled(_isEstimateElo: bool) -> void:
	lobby_players_list.refreshAllElo()
	balancer.startBalancing()

func showShortNamesLevel():
	match short_names_setts.value:
		2.:
			short_names_label.text = "Names full:"
		1.:
			short_names_label.text = "Names with no clans:"
		0.:
			short_names_label.text = "Names short:"

func _on_short_names_setts_changed(_value: float) -> void:
	showShortNamesLevel()
	lobby_players_list.refreshAllNames()
	balancer.startBalancing()
