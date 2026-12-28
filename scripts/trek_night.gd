extends Node2D
## «Поход», бой «Ночь»: темнота поверх поля. Светло вокруг своих танков, у врагов горят только фары.
## Рисует каждый у себя; на хосте и у врагов-ботов ничего не меняется.

const LAMPS := 24
const CODE := "shader_type canvas_item;
uniform vec3 lamps[24];
uniform int count = 0;
varying vec2 at;
void vertex() { at = VERTEX; }
void fragment() {
	float dark = 1.0;
	for (int i = 0; i < count; i++) {
		dark = min(dark, smoothstep(lamps[i].z * 0.5, lamps[i].z, distance(at, lamps[i].xy)));
	}
	COLOR = vec4(0.015, 0.02, 0.06, dark * 0.9);
}"

var trek: Node
var _list := PackedVector3Array()


func _ready() -> void:
	z_index = 50
	var sh := Shader.new()
	sh.code = CODE
	material = ShaderMaterial.new()
	material.shader = sh
	_list.resize(LAMPS)
	_process(0.0)


func _draw() -> void:
	draw_rect(trek.WORLD.grow(1200.0), Color.WHITE)


func _process(_delta: float) -> void:
	var game: Node = trek.game
	var n := 0
	for id in game.tanks:
		var t: Node2D = game.tanks[id]
		var ours: bool = game.teams.get(id, 0) == 0
		if n >= LAMPS or (t.dead and not ours):
			continue
		_list[n] = Vector3(t.position.x, t.position.y, trek.NIGHT_R * (0.6 if t.dead else 1.0) if ours else trek.NIGHT_LAMP)
		n += 1
	material.set_shader_parameter("lamps", _list)
	material.set_shader_parameter("count", n)
