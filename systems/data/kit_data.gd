extends Resource
class_name KitData
## The colours a team plays in. Pure data, no behaviour: KitRules decides who wears what,
## and player_figure.gdshader draws the patterns.

## Where the second colour goes. player_figure.gdshader numbers these the same way, so add
## new ones at the end. KitRules.SECONDARY_SHARE needs an entry for each.
enum Pattern { PLAIN, HOOPS, STRIPES, SASH, CHEVRON, HALVES, BAND, YOKE, SLEEVES, QUARTERS }

@export var pattern: Pattern = Pattern.PLAIN
@export var primary: Color = Color(0.22, 0.42, 0.78)
@export var secondary: Color = Color(0.95, 0.95, 0.97)
@export var shorts: Color = Color(0.95, 0.95, 0.97)
@export var socks: Color = Color(0.22, 0.42, 0.78)
