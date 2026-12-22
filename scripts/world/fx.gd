class_name Fx
extends Node3D
## Short-lived visual effect node, freed when its life ends.

var life := 0.25
var age := 0.0
var velocity := Vector3.ZERO
var gravity := 0.0
var spin := Vector3.ZERO
var scale_from := 1.0
var scale_to := 1.0


func _process(delta: float) -> void:
	age += delta
	if age >= life:
		queue_free()
		return
	var k := clampf(age / maxf(life, 0.001), 0.0, 1.0)
	velocity.y -= gravity * delta
	position += velocity * delta
	if spin != Vector3.ZERO:
		rotation += spin * delta
	var s := lerpf(scale_from, scale_to, k)
	scale = Vector3(s, s, s)
