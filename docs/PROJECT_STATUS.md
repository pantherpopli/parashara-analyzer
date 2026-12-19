# Parashara Analyzer project status

## M4 Batch 4A

Checks run on 2026-12-19 with Flutter 3.47.1 and Dart 3.13.1.

- [x] Review repository instructions, Flutter source, backend API schemas and routes, and Git worktree.
- [x] Confirm approved dependency resolution with `flutter pub get --offline`. Exit code 0. The lockfile resolves `file_selector 1.1.0`, `http 1.6.0`, `uuid 4.5.3`, and Flutter SDK `integration_test 0.0.0`.
- [x] Review backend origin validation in `lib/core/config/backend_config.dart`. Debug HTTP is limited to localhost, loopback, and the Android emulator host alias. HTTPS is accepted.
- [x] Review immutable API models in `lib/features/ingest/ingest_models.dart` against the Python schemas for PDF metadata, extracted pages, candidates, verification, verified values, health, and errors.
- [x] Review the injected client in `lib/features/ingest/documents_api.dart`. It streams multipart PDFs, validates size before opening the stream, preserves caller-supplied verification request IDs, and rejects redirects.
- [x] Run `flutter analyze --no-pub`. Exit code 0, no issues found.
- [x] Run `flutter test --no-pub`. Exit code 0, 42 tests passed.
- [x] Verify Windows debug compilation. CMake/Ninja with MSVC built the x64 runner and `file_selector_windows_plugin.dll` after changing the warning-disable flag to `/wd4100` in the temporary generated Ninja file. The standard Flutter/MSBuild run exited 1 with `FileTracker` `E_ACCESSDENIED`.
- [x] Verify the Android debug build. The approved network-enabled `flutter build apk --debug --no-pub` exited 0 and produced `build/app/outputs/flutter-apk/app-debug.apk` in 11.4 seconds. The build used workspace-local Gradle and Android debug signing directories, with Kotlin incremental compilation disabled for the build check.
- [x] Run `git diff --check` and inspect the index. No whitespace errors or staged changes were reported.

The checks used a writable temporary copy of the installed Flutter SDK and the existing Pub cache. The Android picker plugin declares minSdk 24, which matches the Flutter SDK default inherited by the app. Verification covered native builds. Live-device testing remains pending.

## M4 Batch 4B

- [x] Wire the approved native PDF picker and screen-owned controls to the existing document API through an app-owned controller.
- [x] Show transfer progress, extraction wait, upload errors, document metadata, exact extracted page text, and the no-text state.
- [x] Keep the current document across Import Report and Verification navigation. Retry a failed page read by document ID and keep the previous document visible if a replacement upload fails.
- [x] Run `flutter analyze --no-pub`. Exit code 0, no issues found.
- [x] Run `flutter test --no-pub`. Exit code 0, 47 tests passed. Workflow tests used synthetic data and injected picker and transport doubles.

Use `--dart-define=BACKEND_BASE_URL=http://127.0.0.1:8000` for a local Windows debug session or a physical Android debug session with `adb reverse`. Use `http://10.0.2.2:8000` for the Android emulator. Batch 4B verification covered Flutter widget and controller behavior. Native picker and live-backend checks remain pending.

## M4 Batch 4C

- [x] Load page-linked candidates and verified text in the Verification screen. Offer decision history on demand and show candidate and verified panes side by side when space permits.
- [x] Submit accept, reject, and correct decisions with the candidate version and a UUIDv4 request ID. Keep exact source text and edited text.
- [x] Keep an ambiguous submission in memory for exact retry. Refresh after stale decisions, retain editable input, and require a new confirmation. Keep the current document while a decision is unresolved.
- [x] Run `flutter analyze --no-pub`. Exit code 0, no issues found.
- [x] Run `flutter test --no-pub`. Exit code 0, 53 tests passed. Verification tests used a synthetic document and an injected HTTP client.

## M4 Batch 4D

- [x] Run `flutter analyze --no-pub`. No issues found.
- [x] Run `flutter test --no-pub`. 53 tests passed.
- [x] Run `python -B -m pytest backend/tests/ -q -p no:cacheprovider` with the backend virtual environment. 53 passed, 1 existing Starlette/AnyIO `BlockingPortal` deprecation warning.
- [x] Run the live synthetic workflow against single-worker FastAPI on Windows, an Android x64 emulator, and a Lenovo TB-8504X tablet running Android API 28. One integration test passed on each target. It covered mixed and blank PDFs, page provenance, a dropped HTTP 201 decision response, exact HTTP 200 replay, one stored decision, and phone, tablet, and desktop layout widths.
- [x] Open the native Android system PDF chooser on the emulator and the USB-connected tablet. Import Report uploaded the selected synthetic PDF and displayed extracted text on both. The tablet showed both text pages and the intervening blank page.

The Windows native integration run used the cached engine revision explicitly after the first attempt stopped at SDK bootstrap. The automated tests inject a synthetic file selection. The Android picker checks exercise the real system chooser separately. The tablet used USB reverse forwarding, and the emulator used `10.0.2.2`.

With the backend running locally on port 8000, repeat the Windows host test with `flutter test --dart-define=BACKEND_BASE_URL=http://127.0.0.1:8000 tool/batch4d/host_workflow_test.dart`. Run the native suite with `flutter test -d <device> --dart-define=BACKEND_BASE_URL=<origin> integration_test/document_workflow_test.dart`.

## M4 closeout

- [x] Windows native chooser passed with a synthetic three-page PDF, a local FastAPI server, and the live verification workflow. The test selected the real file via Windows dialog controls and verified page order, the blank middle page, candidates on pages 1 and 3, and exact decision replay. The second, all-blank fixture still uses the injected picker.
- [x] 53 Flutter and 53 backend tests passed. The existing backend deprecation warning remains.

To repeat, decode the mixed fixture in `integration_test/support/live_document_workflow.dart` as `synthetic-mixed.pdf`. Add `--dart-define=TEST_NATIVE_PICKER=true` to the native suite command above with device `windows` and select that file when prompted. Use synthetic data only.

## M5A

- [x] Document the [PostgreSQL schema and transaction design](architecture/M5A_POSTGRESQL.md).
- [ ] M5B is next. Configure PostgreSQL and validate reversible migrations on a disposable database. The current backend still loses records at shutdown.

## M5B - 2026-12-20

- [x] Start local PostgreSQL 17 on loopback with isolated migration and runtime roles. Apply schema 001 and validate API startup permissions.
- [x] Run the backend suite on a disposable Compose database. 56 passed with one existing Starlette deprecation warning. Verified up/down/up, rollback refusal on populated tables, byte preservation, cross-document constraints, request uniqueness and denied writes outside the runtime grants.
- [x] M5C added PostgreSQL storage for uploads, pages and candidates. See [local setup](../backend/README.md#local-postgresql-17-m5b).

## M5C through M5E and M6 start

- [x] Persist uploads atomically including blank pages and source-linked candidates. Discard original PDF bytes.
- [x] Persist decisions and exact retries across API restarts. Serialize concurrent decisions per document.
- [x] Add the paginated Document library to Import Report. Reopen pages and review history without another upload. Configure DATABASE_URL for persistence.
- [x] Verify 57 default backend tests (3 PostgreSQL tests skipped), 30 checks in the separate PostgreSQL run, 54 Flutter tests, clean Flutter analysis and a live Flutter host workflow against disposable PostgreSQL. The backend deprecation warning remains. Android hardware was not retested for this change.
- [x] Start M6 with backend/app/schemas/source_fields.py. Project exact spans from accepted or corrected values with document, page, candidate, decision and version references. Offsets are Unicode code points, end exclusive.
- [x] M6 source mapping. Verified pages now support explicit selection, confirmation, replacement and removal. A field and row identify a slot in the document. Repeated planetary and Vimshottari records use distinct rows. No astrology values are inferred.
- [x] PostgreSQL migration 002 stores revisioned selection references. The API resolves current decisions and excludes superseded sources. Local development schema upgraded from 1 to 2 with zero documents and decisions before and after.
- [x] Flutter analysis clean, 55 Flutter tests and the live Flutter host workflow passed. Android hardware and the native Windows picker were not rerun for M6.
- [x] M6 backend checks passed. The default suite had 59 passes and 3 database skips. The disposable PostgreSQL suite had 33 passes, including row replacement and removal. The existing Starlette deprecation warning remains.
