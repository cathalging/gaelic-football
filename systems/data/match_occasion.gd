extends Resource
class_name MatchOccasion
## Where and when a match is played, and who came to see it. Only for show: nothing in a match may
## be decided by it. Occasions works one out.

enum Ground {
	PARISH,     ## a field with a small stand and a rail
	TOWN,       ## a stand, terraces and houses all round
	COUNTY,     ## a full ring of terraces
	NATIONAL,   ## the biggest stadium in the country, in two tiers
}

enum Weather { CLEAR, CLOUDY, RAIN, FOG, FROST }

@export var ground: Ground = Ground.COUNTY
@export var place: String = ""                    ## "St Brigid's Park"
@export var title: String = ""                    ## "All-Ireland final"
## Share of the places filled, 0 to 1.
@export_range(0.0, 1.0) var filled: float = 0.88
@export var attendance: int = 0
## Share of the supporters who came for the away team, 0 to 1. On neutral ground it is a half.
@export_range(0.0, 1.0) var away_share: float = 0.5
@export var weather: Weather = Weather.CLOUDY
## Played in the dark, under floodlights.
@export var is_evening: bool = false
## A final, with flags and a presentation.
@export var is_final: bool = false
## Between local rivals.
@export var is_derby: bool = false
