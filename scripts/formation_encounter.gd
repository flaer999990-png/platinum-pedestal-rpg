extends Resource

@export_range(20, 20) var width: int = 20
@export_enum("player", "enemy") var first_team: String = "player"
@export var starting_units: Array[Dictionary] = []
@export var reinforcement_units: Array[Dictionary] = []
@export var wave_turn: int = 3
@export var costs: Dictionary = {"step": 1, "swap": 1, "attack": 1, "jump": 2, "leap_strike": 3, "rush_strike": 2, "guard": 1}
@export var movement_grants: Dictionary = {"rush_strike": 1}
# Distance includes the landing cell: three cells means crossing two cells.
@export_range(2, 4) var jump_range: int = 3
