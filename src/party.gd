extends Node
## Ballkickers' view of the GameNight SDK (the `GameNight` autoload): local
## seats in party order, profiles by player id, and one `command` per host
## event so main.gd handles the lifecycle in one place. The SDK owns the
## connection, sessions, settings replay and window manners (GameNightScreen).
signal command(message: Dictionary)
var managed: bool:
	get: return GameNight.launched_by_daemon
	set(value): GameNight.launched_by_daemon = value
var session: String:
	get: return GameNight.session
var profiles: Dictionary = {}
var frames: Dictionary = {}
## The people of this round, by player id in seat order. Someone who leaves
## mid-match keeps their place in this list (an empty seat), so everyone
## else keeps steering their own athletes.
var round_ids: Array = []

func _ready() -> void:
	GameNight.declare_settings(preload("res://src/settings.gd").SPECS)
	GameNight.prepared.connect(func(id: String, seats: Array, players: Array) -> void:
		update_profiles(players)
		frames.clear()
		round_ids.clear()
		for seat in live_humans(): round_ids.append(seat_id(seat))
		command.emit({"type": "prepare", "session": id, "seats": seats, "players": players}))
	GameNight.started.connect(func(id: String) -> void: command.emit({"type": "start", "session": id}))
	GameNight.paused.connect(func(id: String) -> void: command.emit({"type": "pause", "session": id}))
	GameNight.resumed.connect(func(id: String) -> void: command.emit({"type": "resume", "session": id}))
	GameNight.disposed.connect(func(id: String) -> void:
		round_ids.clear()
		command.emit({"type": "dispose", "session": id}))
	GameNight.roster_changed.connect(func(_seats: Array, players: Array, _presence: Array) -> void:
		update_profiles(players)
		command.emit({"type": "party_updated"}))
	# A profile picked up in the lobby: new name, colours and face, same match.
	GameNight.players_updated.connect(func(players: Array) -> void:
		update_profiles(players)
		command.emit({"type": "party_updated"}))
	GameNight.controllers_changed.connect(func(controllers: Array) -> void:
		frames.clear()
		for record in controllers: frames[str(record.get("controller", ""))] = record
		command.emit({"type": "controller_frame"}))
	GameNight.setting_changed.connect(func(key: String, value: Variant) -> void:
		command.emit({"type": "setting_changed", "key": key, "value": value}))

## Feed one host message through the SDK, as if it came over the socket.
func handle(message: Dictionary) -> void:
	GameNight._handle(message)

func update_profiles(players: Array) -> void:
	for p in players: profiles[str(p.get("id", ""))] = p

func seat_id(seat: Dictionary) -> String:
	return str(seat.get("occupant", {}).get("player_id", ""))

func live_humans() -> Array:
	var result: Array = []
	for seat in GameNight.party.get("seats", []):
		if seat.get("occupant", {}).get("kind", "") == "local": result.append(seat)
	return result.slice(0, 6)

## The round's people in order; {} for someone who left mid-match.
func human_seats() -> Array:
	var live := live_humans()
	if round_ids.is_empty(): return live
	var result: Array = []
	for id in round_ids:
		var found: Dictionary = {}
		for seat in live:
			if seat_id(seat) == id: found = seat
		result.append(found)
	return result

## Places in human_seats() whose person left the party this round.
func gone() -> Array:
	var result: Array = []
	var seats := human_seats()
	for h in seats.size():
		if seats[h].is_empty(): result.append(h)
	return result

func read_seat(index: int) -> Dictionary:
	var humans := human_seats()
	if index >= humans.size(): return {}
	return GameNight.frame_for_seat(int(humans[index].get("index", -1)))
