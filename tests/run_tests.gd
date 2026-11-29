extends SceneTree
## Headless test runner. Usage:
##   godot --headless --path . -s res://tests/run_tests.gd [-- --only=test_file_stem]
## Any engine/script error logged while a test runs fails that test.


class ErrorCatcher extends Logger:
	var errors: Array[String] = []
	var mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		mutex.lock()
		errors.append("%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function])
		mutex.unlock()

	func take() -> Array[String]:
		mutex.lock()
		var out := errors.duplicate()
		errors.clear()
		mutex.unlock()
		return out


var _catcher := ErrorCatcher.new()


func _initialize() -> void:
	OS.add_logger(_catcher)
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	var files: Array[String] = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			if only == "" or f.get_basename() == only:
				files.append(f)
	files.sort()
	var passed := 0
	var failed := 0
	_catcher.take()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("FAIL %s: script failed to load" % f)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			var t: TestCase = script.new()
			t.tree = self
			await t.call(name)
			t.cleanup()
			await process_frame
			var errs := _catcher.take()
			var problems: Array[String] = t.failures.duplicate()
			for e in errs:
				problems.append("error: " + e)
			if problems.is_empty():
				passed += 1
				print("PASS %s::%s" % [f.get_basename(), name])
			else:
				failed += 1
				print("FAIL %s::%s: %s" % [f.get_basename(), name, " | ".join(problems)])
	print("RESULT passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)
