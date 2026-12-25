extends SceneTree
## Headless UI smoke test.
## Run: godot --headless --path . --script tests/ui_smoke.gd
## (or: godot --headless --path . -- --smoke)
## Instantiates the main scene, starts a 1-human + 1-AI game, simulates
## actions through the UI path, checks the pass-&-play / privacy covers.
## Prints PASS/FAIL; exit code 0 = pass.

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		print("UI SMOKE FAIL: main scene failed to load")
		quit(1)
		return
	var main: Control = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var ok: bool = await main.run_smoke()
	quit(0 if ok else 1)
