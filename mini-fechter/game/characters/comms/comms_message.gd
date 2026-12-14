class_name CommsMessage
extends RefCounted
## One shouted message passed between allies: who shouted, what it is about,
## where it happened, how old the news is, and how many relays remain.
##
## Immutable after creation: relaying creates a copy with incremented age and
## decremented hops_left so recipients never mutate each other's messages.
## Age is tracked via component delta, so messages never go stale during pause.

enum Kind {
	## An enemy was spotted at `position`. `subject` is that enemy.
	ENEMY_SPOTTED,
	## An ally needs help at `position`. `subject` is the nearest threat, if any.
	HELP_NEEDED,
}

static var _next_id: int = 1

var id: int = 0
var kind: Kind = Kind.ENEMY_SPOTTED
var team_id: int = 0
## Who originally shouted this message.
var origin: Character = null
## The enemy spotted (or the threat that triggered a help call; may be null).
var subject: Character = null
## World position of the subject (or of `origin` when subject is null).
var position: Vector2 = Vector2.INF
## Seconds elapsed since the original shout.
var age: float = 0.0
## How many more times this message may be relayed.
var hops_left: int = 0
## True if this message has already been relayed at least once.
var is_relay: bool = false


func _init(msg_kind: Kind = Kind.ENEMY_SPOTTED, msg_team_id: int = 0,
		msg_origin: Character = null, msg_subject: Character = null,
		msg_position: Vector2 = Vector2.INF, msg_hops_left: int = 0,
		msg_id: int = -1, msg_age: float = 0.0, relayed: bool = false) -> void:
	id = msg_id if msg_id >= 0 else _allocate_id()
	kind = msg_kind
	team_id = msg_team_id
	origin = msg_origin
	subject = msg_subject
	position = msg_position
	hops_left = msg_hops_left
	age = msg_age
	is_relay = relayed


## Copy prepared for the next hop in the relay chain.
func for_relay(delay: float) -> CommsMessage:
	return CommsMessage.new(kind, team_id, origin, subject, position,
			maxi(hops_left - 1, 0), id, age + maxf(delay, 0.0), true)


static func _allocate_id() -> int:
	var allocated := _next_id
	_next_id += 1
	return allocated
