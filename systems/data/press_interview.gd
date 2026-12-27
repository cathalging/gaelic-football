extends Resource
class_name PressInterview
## An interview a manager has been asked for before their next match. Pure data: Press has the
## questions and what the answers do.

@export var outlet: String = ""
@export var journalist: String = ""
## Keys of PressQuestions.ALL, in the order they are asked.
@export var questions: Array[String] = []
## The player each question is about, or 0.
@export var player_ids: Array[int] = []
## The club each question is about, or 0.
@export var club_ids: Array[int] = []
## The answers given so far, as places in each question's answers.
@export var answers: Array[int] = []
