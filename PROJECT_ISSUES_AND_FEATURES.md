# HISAAB — Project Issues and Features Audit

This report records an implementation and publication-readiness audit of the current HISAAB workspace. It does not certify the app as release-ready. The audit did not modify source code, run builds or tests, stage files, create commits, or push changes.

## A. Executive Summary

The repository contains a substantial local-first Flutter implementation: typed finance services and repositories, ledger transactions, budget and savings workflows, candidate review, CSV import/export, local backup/restore, and Android notification capture. Important boundaries are enforced in the data model, including confirmed-only ledger transactions, single-row transfers, local reporting dates, and integer minor-unit money.

Publication should wait. The worktree contains a large uncommitted implementation, backup encryption and app lock are not implemented, device-level notification permission behavior has not been validated, and database migration compatibility is unverified. Documentation also conflicts about whether a future remote capability is allowed.

## B. Git and Workspace State

- Branch: `master`.
- `HEAD` and `origin/master`: `ba6856de1988f9781fa63874c6c06df6ac27c4cc`.
- Existing changes before this report: 24 modified tracked files, 8 untracked files, and no staged changes.
- The modified files span Android integration, data/domain layers, UI, dependencies, and tests. The untracked items include notification/UI implementation, tests, and `readthisfirst`.
- Backup branch `backup/pre-copilot-fix` points to the same commit as `HEAD`. The previously verified external backup is `C:\Users\user\Desktop\Hisaab_backup_20261118_234215`.
- `readthisfirst` is untracked and was not changed. Its publication status remains undecided.

## C. Product Scope and Documentation

The app's declared baseline is offline, local-only operation. The local contract and open-decisions document explicitly place remote sync, backend services, login, APIs, and cloud storage outside project scope ([03-local-app-contract.md](03-local-app-contract.md), [06-open-decisions.md](06-open-decisions.md), [SECURITY_AND_PRIVACY.md](SECURITY_AND_PRIVACY.md)).

There is a documentation inconsistency: [README.md](README.md) says a future remote capability could be introduced as a separately approved feature, while the local contract says remote work is permanently outside this project. Reconcile this before publication so the product boundary is unambiguous. No cloud, backend, API, login, or sync implementation was added in this audit.

## D. Implemented Functionality

The following are present in the current implementation; this is not a claim that every workflow has been release-validated:

- **Ledger and accounts:** typed account and transaction operations, opening balances, and balances derived from the opening balance plus ledger activity ([drift_hisaab_repository.dart](lib/core/data/drift_hisaab_repository.dart)).
- **Transactions and transfers:** money uses integer minor units; transaction rows require `verification = 'confirmed'`; transfers use a single transaction with distinct source and destination accounts.
- **Candidates and imports:** notification/SMS/import signals are represented as review candidates; CSV preview and duplicate review precede ledger commit. Candidate confirmation is explicit. Duplicate marking links to a specific transaction, but candidate-to-candidate resolution is not supported.
- **Budgets and savings:** fixed and percentage allocation budgets, allocation groups and income-base modes, fixed-budget updates, savings-goal updates, and ledger-derived budget spending are implemented in the repository/service paths.
- **Categories:** subcategory rename/update flows are present. Referenced records use archive-safe behavior.
- **Files:** local CSV export/import and JSON backup/restore are implemented. Restore validates the file and requires confirmation; UI tests cover file selection and confirmation.
- **Notification capture:** an Android `NotificationListenerService` queues local candidates. The manifest uses `BIND_NOTIFICATION_LISTENER_SERVICE`; no `INTERNET`, SMS, or `RECEIVE_SMS` permission was found. SMS remains unavailable/policy-gated.

## E. Known Gaps and Deferred Features

- **Backup confidentiality:** backup and CSV files are plaintext. SHA-256 provides a checksum, not encryption or authentication. The UI discloses this; encrypted backup remains a product/security decision.
- **App lock:** PIN and biometric authentication are explicitly deferred and not implemented. Do not claim financial data is protected by either.
- **Budget alerts:** a local preference exists, but notification delivery is not implemented.
- **Notification validation:** native/device-level granted, denied, revoked, and re-check behavior lacks device instrumentation coverage. Existing tests do not establish end-to-end behavior on Android devices.
- **Duplicate workflow:** candidates can be marked duplicate against a transaction, but linking/resolving one candidate against another is not available.
- **Account presentation:** account editing supports opening balance, but there is no dedicated account detail/balance view.

## F. Data Model and Migration Risks

- The database declares schema version `1`. Its upgrade callback only handles databases with a version below `1` by seeding defaults; no later-version migration path or migration regression test was found in the reviewed implementation ([app_database.dart](lib/core/data/app_database.dart), [local_backend_test.dart](test/core/data/local_backend_test.dart)).
- The current uncommitted diff to `app_database.dart` is formatting-only. The schema version itself is unchanged from `HEAD`. Whether any previously distributed version-1 database has a different schema is unknown; therefore compatibility is an **unverified release risk**, not a confirmed data-loss defect.
- The documented minimum expense-category set differs from the categories seeded by the implementation. Align [DATABASE_SCHEMA.md](DATABASE_SCHEMA.md) with `AppDatabase._seedDefaults()` before treating the schema document as an exact implementation specification.
- Opening balance is stored on the account and used as a balance baseline; it is not itself a transaction. Ledger-derived spending and reports should remain based on confirmed transaction rows.

## G. Privacy and Secrets Audit

- Manifest inspection confirmed the notification service is protected by `android.permission.BIND_NOTIFICATION_LISTENER_SERVICE`. No `INTERNET`, `READ_SMS`, `RECEIVE_SMS`, or `SEND_SMS` permission was found in the inspected manifest. Widget tests also assert that `INTERNET` is absent ([AndroidManifest.xml](android/app/src/main/AndroidManifest.xml), [widget_test.dart](test/widget_test.dart)).
- The notification service is designed to forward normalized local candidate data; the reviewed code does not establish device-level guarantees for every Android notification source. Raw message-body logging was not found in the reviewed paths.
- `gitleaks` was unavailable. A local redacted pattern scan found **zero matches** for the selected strong credential formats in scanned text files and **zero matches** in 27 reachable Git commits. A separate credential-assignment heuristic also found zero candidates in the scanned worktree and history. No matched values were emitted.
- The generated-artifact scan covered readable text files up to 10 MB in `build`, `.dart_tool`, and `android/.gradle`; binary files and larger files were not searched. Pattern scans are not exhaustive and do not prove that no secret exists. No credential exposure is confirmed by this scan, but the result is not a complete secrets certification.
- `.gitignore` covers common build, environment, key, and keystore files; explicit PEM/P12/PFX certificate patterns were not present in the reviewed ignore rules. Review any local signing material before publication.

## H. Build and Test Evidence

The original audit did not run a build, analyzer, or test command. During the later pre-push check, `flutter analyze` passed with no issues. The full `flutter test` run executed 38 tests: 37 passed and one failed because a candidate test fixture used the current local date for a UTC instant one hour earlier, which can fall on the previous local date near midnight. The fixture now derives the local date and UTC offset from each candidate's own instant. The targeted failing test passed after that change. The full suite was not rerun after the fixture correction, so a post-fix full-suite pass is not claimed.

Earlier session records also report a successful Flutter test run with 38 tests and a successful ARM64/no-pub debug APK build:

```text
flutter build apk --debug --target-platform android-arm64 --android-project-arg=android.injected.build.abi=arm64-v8a --no-pub
```

Those are historical results, not revalidated results for this audit. The plain `flutter build apk --debug` had previously failed during JNI/CMake metadata configuration with Windows file-sharing errors; a responsible process was not established. Do not treat the workaround as a root-cause fix.

## I. GitHub Publication Readiness

`origin/master` matches local `HEAD`, and no changes were staged or pushed. The working tree nevertheless contains 24 modified tracked files and 8 untracked files, including implementation and test work. Review and test that work as a coherent release before staging or publishing it.

The audit report is the only file added by this audit. `readthisfirst` was not modified and should not be included in any publication unless its contents and intended audience are reviewed and the user explicitly approves its publication. No commit or push was made.

**Readiness assessment:** not ready for publication as-is. The exact publication scope has not been approved; documentation consistency, release validation, migration compatibility, and the deferred security features need explicit treatment.

## J. Remaining Decisions and Recommended Follow-Up

1. Resolve the README versus local-contract statement about future remote capabilities.
2. Decide whether encrypted backups and PIN/biometric app lock are required before release; until then, preserve the current explicit disclosures.
3. Establish whether any earlier app build shipped schema version `1`; if so, compare its schema and add a versioned migration and migration test where needed.
4. Align the documented default expense categories with the implementation.
5. Add Android device-level checks for notification permission grant, denial, revocation, and candidate-only capture before claiming those behaviors are fully verified.
6. Review the uncommitted changes and decide whether `readthisfirst` should be published. No files have been staged or published.

## K. Post-Audit Implementation Status

The following concrete implementation gaps from this report have now been addressed:

- Added a dedicated account detail view with opening balance, current balance, account metadata, and recent ledger transactions.
- Added candidate-to-candidate duplicate resolution in addition to duplicate linking against a confirmed transaction.
- Added a PIN-based app lock with a salted SHA-256 hash stored in local settings.
- Added local in-app budget threshold/limit alerts controlled by the existing budget-alert preference.
- Aligned the default category seed set with the 15-category database specification.
- Added PEM/P12/PFX signing-material ignore patterns.

The remaining publication decisions are:

- Encrypted backups and database encryption remain an explicit product/security decision.
- Android notification grant/deny/revoke behavior still requires real-device instrumentation.
- Migration compatibility from any previously shipped schema remains unverified until a real prior database is available.
- SMS remains disabled until Android distribution-policy eligibility is confirmed.
