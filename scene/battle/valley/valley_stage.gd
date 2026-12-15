extends Node2D

## 独立立体布景。只输出一张低分辨率纹理，战斗精灵与 UI 仍由原来的 CanvasLayer 绘制。
@onready var world: SubViewport = $World
@onready var landscape: MeshInstance3D = $World/Landscape
@onready var camera: Camera3D = $World/Camera
@onready var sun: DirectionalLight3D = $World/Sun
@onready var surface: ShaderMaterial = $World/Landscape.material_override
@onready var sky: ShaderMaterial = $Sky.material

var elapsed := 0.0
var yaw := 0.0
var amber := 0.0
var sunset := false
var paused := false
var pan := 0.0


## 挂接独立视口，确保第一帧已对齐战斗中线。
func _ready() -> void:
	$Pixels.texture = world.get_texture()
	_process(0.0)


## 仅改变背景的像素密度，保持角色、界面和透视构图不变。
func toggle_resolution() -> void:
	world.size = Vector2i(480, 320) if world.size.x == 240 else Vector2i(240, 160)


## 环绕双方的脚下中点。远程演出时跟随原战斗相机的横移。
func _process(delta: float) -> void:
	var direction := int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A))
	yaw = clampf(yaw + direction * delta * 0.24, -0.24, 0.24)
	if not paused:
		elapsed += delta
		amber = move_toward(amber, float(sunset), delta * 0.46)
	var angle := yaw
	camera.position = Vector3(sin(angle) * 10.7 - pan / 15.0, 3.85, cos(angle) * 10.7)
	camera.rotation = Vector3(-0.204, angle, 0.0)
	sun.look_at_from_position(Vector3(8.0, 13.0 - amber * 9.0, sin(elapsed * 0.14) * 3.0 + 3.5), Vector3.ZERO)
	sun.light_color = Color.WHITE.lerp(Color("#ffca94"), amber)
	sky.set_shader_parameter("yaw", -angle * 150.0)
	for mat: ShaderMaterial in [sky, surface]:
		mat.set_shader_parameter("clock", elapsed)
		mat.set_shader_parameter("amber", amber)
