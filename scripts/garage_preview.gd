extends Control
## Крутящийся танк в гараже.

const TankScript := preload("res://scripts/tank.gd")
var t := 0.0


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	draw_set_transform(size / 2, -PI / 2 + sin(t * 0.8) * 0.5, Vector2(3.2, 3.2))
	TankScript.draw_hull(self, Color(Profile.color), Profile.skin, "", sin(t * 1.3) * 0.8, 5.0, Profile.cosmetics())
