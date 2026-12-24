#!/usr/bin/env bash
set -euo pipefail

flutter create . --platforms=android --project-name phitac
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
