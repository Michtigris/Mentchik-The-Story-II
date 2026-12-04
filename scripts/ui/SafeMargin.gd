extends Node
## Garde un élément du HUD (en haut à gauche) hors de l'encoche et des coins arrondis du téléphone.
## `target` est replacé à `base` + marges sûres de la page (TouchControls.safe_left / safe_top, nulles sur PC).

const TouchControlsScript = preload("res://scripts/ui/TouchControls.gd")

var target: Control
var base := Vector2.ZERO

static func attach(control: Control) -> void:
	var follower: Node = load("res://scripts/ui/SafeMargin.gd").new()
	follower.target = control
	follower.base = control.position
	control.add_child(follower)

func _process(_delta: float) -> void:
	if target != null:
		target.position = base + Vector2(TouchControlsScript.safe_left, TouchControlsScript.safe_top)
