class_name GameVersion
extends RefCounted
## GameVersion — which version of the game this is, for the main menu and for computers that
## want to play together. The number is `application/config/version` in project.godot: raise it
## whenever a new package is given out (tools/package/). The build is the commit it was made from.

## Written by tools/package/package_windows.py. When run from the project, Git knows instead.
const BUILD_FILE := "res://build.txt"
const _GIT := "res://.git/"
const _BUILD_LENGTH := 7
const _LONGEST := 24   ## characters of another computer's version worth repeating


static func number() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## The commit this was made from, shortened, or "" if nothing says.
static func build() -> String:
	var found := _read(BUILD_FILE)
	if found == "":
		found = _read(_GIT + "HEAD")
		if found.begins_with("ref: "):
			found = _commit_of(found.trim_prefix("ref: "))
	return found.left(_BUILD_LENGTH)


## For people to read, such as "0.2 (96d048e)".
static func label() -> String:
	return number() if build() == "" else "%s (%s)" % [number(), build()]


## What a guest adds to its first message to a host.
static func introduce(hello: Dictionary) -> Dictionary:
	hello["game"] = number()
	hello["game_label"] = label()
	return hello


## Why a guest with this first message can't play with this computer, or "" if they can.
## `talks_alike` is whether the messages and saves of the two are the same.
static func refusal(hello: Dictionary, talks_alike: bool) -> String:
	if talks_alike and str(hello.get("game", "")) == number():
		return ""
	return "You and the host have different versions of the game. The host has %s and you have %s." % [
			label(), str(hello.get("game_label", "an older one")).left(_LONGEST)]


static func _commit_of(branch: String) -> String:
	var commit := _read(_GIT + branch)
	if commit == "":   # Git tidies branches away into one file now and then
		for line in _read(_GIT + "packed-refs").split("\n"):
			if line.ends_with(" " + branch):
				return line.get_slice(" ", 0)
	return commit


static func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""
