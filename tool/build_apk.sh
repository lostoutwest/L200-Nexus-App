#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get
flutter test tool/render_widget_faces_test.dart
flutter build apk "$@"
