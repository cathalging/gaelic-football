extends Resource
class_name CareerMoment
## A day a player won't forget: a first match, a hundredth, a medal (see PlayerStory).

@export var season: int = 0
@export var week: int = 0
@export var title: String = ""   ## e.g. "100 matches"
@export var text: String = ""    ## one line about it
