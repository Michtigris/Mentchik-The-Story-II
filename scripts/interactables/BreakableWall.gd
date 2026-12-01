extends StaticBody2D
## Caisse cassable (img/caisse.png, générée par tools/make_crate_texture.py).

@export var required_force := 1.2

func break_with_force(force_strength: float) -> void:
	if force_strength >= required_force:
		queue_free()
