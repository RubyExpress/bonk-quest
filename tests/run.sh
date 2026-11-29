#!/bin/bash
# Imports the project (builds the class cache), then runs the headless test suite.
# Usage: tests/run.sh [--only=test_file_stem]
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.." || exit 1
"$GODOT" --headless --path . --import >/dev/null 2>&1
"$GODOT" --headless --path . -s res://tests/run_tests.gd -- "$@"
