#!/bin/bash
# Swift Testing for the Foundation-only subset, without a simulator or Supabase.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/NoExcusesCore.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/Sources/No_Excuses" "$work/Tests/CoreTests"
cp Shared/Models/{ActiveWorkoutModels,ExerciseModels,HistoryModels,SyncModels,WorkoutModels,WorkoutLimits}.swift \
   Shared/Storage/AppGroupStore.swift App/Sources/Services/{SmartWorkoutParser,WorkoutParserTokens}.swift \
   App/Sources/Data/{WorkoutSchemaAdapter,WorkoutNoteParser,PeriodicReportEngine,WorkoutMetrics,WorkoutCheckpointStore}.swift "$work/Sources/No_Excuses/"
cp Tests/WorkoutTests.swift "$work/Tests/CoreTests/"
cat > "$work/Package.swift" <<'SWIFT'
// swift-tools-version: 5.10
import PackageDescription
let package = Package(name: "WorkoutCore", platforms: [.macOS(.v14)], targets: [
    .target(name: "No_Excuses"),
    .testTarget(name: "CoreTests", dependencies: ["No_Excuses"])
])
SWIFT
swift test --package-path "$work"
