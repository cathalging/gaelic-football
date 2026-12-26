extends HBoxContainer
## The club's money this season and last, its budgets, what the board wants, and the academy.

signal academy_requested
signal sacking_chosen(allowed: bool)

## Lines of the accounts: name, and the ClubAccounts field.
const IN: Array[Array] = [["Sponsors", &"sponsors"], ["Gate receipts", &"gates"],
		["Prize money", &"prizes"], ["Players sold", &"sales"]]
const OUT: Array[Array] = [["Wages", &"wages"], ["Staff and upkeep", &"upkeep"],
		["Players bought", &"fees"], ["Paid off", &"payoffs"], ["Paid to owners", &"dividends"]]


func show_career(career: Career) -> void:
	if career.world != Career.PRO:
		return
	var club := career.managed_club
	_fill_accounts(club)
	%Balance.text = "Balance %s" % PlayerMarket.money_text(club.balance)
	%Budgets.text = "Transfer budget %s\nWages %s a week, of %s allowed" % [
			PlayerMarket.money_text(club.transfer_budget),
			PlayerMarket.money_text(Finance.wages(club)), PlayerMarket.money_text(club.wage_budget)]
	%Board.text = "Aim: %s\nThe board is: %s\nA happy board gives bigger budgets." % [
			Finance.aim_text(club).to_lower(), Finance.confidence_text(club).to_lower()]
	%Sacking.set_pressed_no_signal(career.can_be_sacked)
	%Academy.text = "Level %d of %d. A better academy brings through better youngsters each season, and costs more to run." % [
			club.academy, Finance.MAX_ACADEMY]
	var cost := Finance.academy_cost(club)
	%Build.visible = club.academy < Finance.MAX_ACADEMY
	%Build.disabled = cost > club.balance
	%Build.text = "Improve it for %s" % PlayerMarket.money_text(cost)


func _ready() -> void:
	%Accounts.set_column_expand_ratio(0, 2)


func _fill_accounts(club: ClubData) -> void:
	%Accounts.clear()
	%Accounts.create_item()
	_add_line(["", str(club.accounts.season),
			str(club.last_accounts.season) if club.last_accounts != null else ""])
	for group: Array in [[IN, "total_in", "All income"], [OUT, "total_out", "All spending"]]:
		for line: Array in group[0]:
			_add_line([line[0], PlayerMarket.money_text(club.accounts.get(line[1])),
					PlayerMarket.money_text(club.last_accounts.get(line[1]))
					if club.last_accounts != null else ""])
		_add_line([group[2], PlayerMarket.money_text(club.accounts.call(group[1])),
				PlayerMarket.money_text(club.last_accounts.call(group[1]))
				if club.last_accounts != null else ""], true)


func _add_line(cells: Array[String], is_total: bool = false) -> void:
	var item: TreeItem = %Accounts.create_item()
	for i in cells.size():
		item.set_text(i, cells[i])
		item.set_text_alignment(i, HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT)
		if is_total:
			item.set_custom_color(i, get_theme_color(&"font_color", &"HeadingLabel"))


func _on_sacking_toggled(on: bool) -> void:
	sacking_chosen.emit(on)


func _on_build_pressed() -> void:
	academy_requested.emit()
