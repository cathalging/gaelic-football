extends Resource
class_name ManagerProfile
## Who a manager is: what the person playing chose, and how good at the job they have become.
## Pure data: Bainisteoir has the rules.

@export var look: LookData = null
@export var age: int = 40
## A place in Bainisteoir.homes().
@export var home: String = ""
## What they did before: a key of Bainisteoir.BACKGROUNDS.
@export var background: String = ""
## What they wear on the line: a place in Bainisteoir.OUTFITS.
@export var outfit: int = 0
## Levels of each of Bainisteoir.SKILLS, 0 to Bainisteoir.MOST, and points to raise them with.
@export var skills: Array[int] = [0, 0, 0, 0, 0]
@export var points: int = 0
