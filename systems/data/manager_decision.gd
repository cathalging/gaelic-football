extends Resource
class_name ManagerDecision
## One thing a manager decided, as plain data. DecisionRules says what each kind needs and
## carries it out.
##
## Every change a manager makes to a career is one of these, so that a career shared over a
## network can later send them to its host. Name players and clubs by id, never by place.

@export var kind: String = ""
## ClubData.id of the club the manager runs.
@export var club_id: int = 0
@export var numbers: Array[int] = []
@export var words: Array[String] = []
## When it was made. CareerManager fills these in.
@export var season: int = 0
@export var week: int = 0
## The minute of the match, for an order given during one (see MatchSquad).
@export var minute: int = 0


static func make(decision_kind: String, club: ClubData, with_numbers: Array[int] = [],
		with_words: Array[String] = []) -> ManagerDecision:
	var d := ManagerDecision.new()
	d.kind = decision_kind
	d.club_id = club.id
	d.numbers = with_numbers
	d.words = with_words
	return d
