class_name ManagerBids
extends RefCounted
## ManagerBids — one manager buying a player from another in the same career. The bid goes to the
## seller's inbox, and the buyer hears the answer in theirs. Once a fee is agreed the player is
## asked to sign as usual (ContractRules.offer).

## Weeks the seller has to answer, counting this one.
const _WEEKS := 2


## Why a bid can't be made, on top of TransferRules.problem(), or "" if it can.
static func problem(career: Career, p: PlayerData, buyer: ClubData, seller: ClubData) -> String:
	var manager := Managers.of(career, seller)
	if _waiting(manager, p, buyer) != null:
		return "%s haven't answered your bid yet." % seller.club_name
	if manager.is_ready and not TransferRules.is_window_open_in(career.current_round + 1):
		return "Their manager has finished for the week, and the window closes after it."
	return ""


static func make(career: Career, p: PlayerData, buyer: ClubData, seller: ClubData, fee: int) -> void:
	TransferRules.talk_with(career, p.id, true).answer = "%s have your bid of %s." % [
			seller.club_name, PlayerMarket.money_text(fee)]
	var weeks := _WEEKS if TransferRules.is_window_open_in(career.current_round + 1) else 1
	Managers.as_manager_of(career, seller, func() -> void:
		var m := Inbox.ask(career, Inbox.BID, "%s bid %s for %s" % [buyer.club_name,
				PlayerMarket.money_text(fee), p.display_name],
				"%s want to sign %s, who is rated %d and worth about %s.\n\n%s" % [
				buyer.club_name, p.display_name, SquadRules.natural_rating(p),
				PlayerMarket.money_text(PlayerMarket.value(p, career.season)),
				"You have until the end of next week to answer." if weeks > 1 \
				else "The window closes at the end of this week."],
				["Accept %s" % PlayerMarket.money_text(fee),
				"Ask for %s" % PlayerMarket.money_text(ClubAI.counter(fee)), "Turn it down"], weeks)
		m.player_id = p.id
		m.club_id = buyer.id
		m.amount = fee)


## Carry out the seller's answer: 0 accept, 1 ask for more, 2 turn it down. Returns false, having
## changed nothing, if the player can't be sold.
static func answer(career: Career, m: InboxMessage, p: PlayerData, buyer: ClubData, choice: int) -> bool:
	var seller := career.managed_club
	if choice == 0 and (not TransferRules.is_window_open(career) \
			or not TransferRules.can_spare(seller, p)):
		return false
	Managers.as_manager_of(career, buyer, func() -> void:
		var talk := TransferRules.talk_with(career, p.id, true)
		if choice == 0:
			talk.fee = m.amount
			talk.refusals = 0
			talk.answer = "%s accept %s. Now agree a contract." % [seller.club_name,
					PlayerMarket.money_text(m.amount)]
		elif choice == 1:
			talk.answer = "%s want %s." % [seller.club_name,
					PlayerMarket.money_text(ClubAI.counter(m.amount))]
		else:
			talk.answer = "%s won't sell for %s." % [seller.club_name,
					PlayerMarket.money_text(m.amount)]
		var news := Inbox.post(career, Inbox.NEWS, "Your bid for %s" % p.display_name,
				talk.answer + "\n\nYou can find them under In talks on the Transfers screen.")
		news.player_id = p.id)
	return true


static func _waiting(manager: ManagerData, p: PlayerData, buyer: ClubData) -> InboxMessage:
	for m in manager.inbox:
		if m.kind == Inbox.BID and m.player_id == p.id and m.club_id == buyer.id and Inbox.can_answer(m):
			return m
	return null
