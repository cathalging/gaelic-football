class_name SoundTakes
extends RefCounted
## Loads the sounds in assets/audio/, which tools/audio/make_sounds.py makes. A sound that
## repeats a lot is saved as several takes (kick_1, kick_2, ...). This joins them into one
## stream that never plays the same take twice running and shifts the pitch and level a little.
##
## The variation uses Godot's own random numbers, never a match's seeded ones, so sound can't
## change a result.

const FOLDER := "res://assets/audio/"


## Every take of `sound` as one stream. `pitch` is the largest change of speed (1.0 = none) and
## `level` the largest change of loudness in dB.
static func stream(sound: StringName, pitch: float = 1.0, level: float = 0.0) -> AudioStream:
	var takes := AudioStreamRandomizer.new()
	takes.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	takes.random_pitch = pitch
	takes.random_volume_offset_db = level
	var single := _load(sound)
	if single != null:
		takes.add_stream(-1, single)
	else:
		var take := _load("%s_1" % sound)
		while take != null:
			takes.add_stream(-1, take)
			take = _load("%s_%d" % [sound, takes.streams_count + 1])
	if takes.streams_count == 0:
		push_error("No sound called %s in %s" % [sound, FOLDER])
	return takes


## A sound that repeats without a gap until it is stopped.
static func loop(sound: StringName) -> AudioStream:
	var looped := _load(sound).duplicate() as AudioStreamOggVorbis
	looped.loop = true
	return looped


static func _load(file: String) -> AudioStream:
	for ending: String in [".wav", ".ogg"]:
		if ResourceLoader.exists(FOLDER + file + ending):
			return load(FOLDER + file + ending)
	return null
