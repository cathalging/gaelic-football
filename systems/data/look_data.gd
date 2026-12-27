extends Resource
class_name LookData
## What a player looks like, whatever kit they have on. Pure data, no behaviour: Appearance
## makes these and PlayerFigure draws them.

## Body widths and hair styles that player sheets have, in sheet order.
enum Build { LEAN, STANDARD, STOCKY }
enum Hair { BALD, CROPPED, SHORT, CURLY, LONG, QUIFF, BUN }

@export var skin: Color = Color8(226, 160, 118)
@export var hair_color: Color = Color8(84, 52, 34)
@export var hair: Hair = Hair.SHORT
@export var has_beard: bool = false
@export var build: Build = Build.STANDARD
## Size compared with an average player. In a match it only counts under a high ball (HighBall.reach_of).
@export var height: float = 1.0
@export var boots: Color = Color8(48, 48, 60)
@export var has_gloves: bool = false
@export var gloves: Color = Color8(48, 48, 60)
