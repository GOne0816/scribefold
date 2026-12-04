# Isolated phone frame probe

The profile entry point uses the real Home, note editor, rendering and navigation code with 402 synthetic notes (including a 180-block mixed document and a locked-card fixture), six open/close cycles, and two 2-second scrolls each in Home and the editor. Firebase is disabled and its files/preferences belong to the separate `com.scribefold.notes.benchmark` package. Production notes/sign-in are never loaded by this entry point.

Build with the installed Flutter SDK:

```sh
ORG_GRADLE_PROJECT_nexaBenchmark=true flutter build apk --profile \
  --target-platform android-arm64 --target tool/performance/phone_probe.dart \
  --dart-define=NEXA_BENCHMARK=true --dart-define=NEXA_BENCHMARK_LABEL=optimized
```

Verify the APK package and launcher with `aapt dump badging` **before installation**. It must be the benchmark package and `com.scribefold.notes.BenchmarkActivity`. Save baseline and candidate APKs separately. Use the same source entry point, synthetic workload, device/settings and build mode for both.

```sh
adb install -r build/app/outputs/flutter-apk/app-profile.apk
adb shell am start -W -n com.scribefold.notes.benchmark/com.scribefold.notes.BenchmarkActivity
```

The phone must be manually unlocked. The harness waits for app resume; a profile-only Activity keeps its own visible window on during the probe and clears that flag at completion. It never dismisses keyguard or changes display/security preferences. The Activity/channel is excluded from release builds. Stop/relaunch the benchmark for another run; remove only this disposable benchmark package after testing.

Read only this package PID's `flutter:I` output. `NEXA_PERF` lines contain synthetic frame statistics: UI/raster microseconds, refresh rate, sample counts and over-budget counts. `NEXA_PERF_DONE` must be present and each phase must contain frames. A locked/off screen run with zero frames is invalid. The engine batches timings, so the delivery wait is outside the measured phase. Long log lines may be truncated by Android. After the **current PID** emits `NEXA_PERF_DONE`, retrieve the complete report (including raw samples) from the benchmark's private workspace:

```sh
adb shell run-as com.scribefold.notes.benchmark cat \
  files/synthetic-LABEL/report.json > report.json
```

Replace `LABEL` with the build's `NEXA_BENCHMARK_LABEL`. A previous report can remain after a relaunch, so never accept that file before the current process completes. Only the synthetic package is read by this command. Do not clear production app data or collect production note/log contents for this probe.

Report cold and warm cycles separately. The frame budget is `1000000 / refresh_hz` microseconds; a frame is over budget if either UI or raster work exceeds it. These are Flutter pipeline timings on the tested workload, not a guarantee of zero dropped display frames, input/network latency, or performance on all devices/content. OS activity and shader/cache/thermal conditions can affect results.

Normal Flutter run/release commands retain the production package, name, activity and Firebase configuration. Set `ORG_GRADLE_PROJECT_nexaBenchmark=false` explicitly for a final release and verify package/signature/permissions before any production update.
