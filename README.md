# HISAAB

## Download and install the Android test APK

1. Open [HISAAB Releases](https://github.com/parthboldhane/Hisaab-Budget-Management-App/releases).
2. Select the latest Android test release and download its `.apk` file from **Assets**.
3. Open the downloaded APK and tap **Install**. If Android blocks it, allow your browser or file manager to install unknown apps in Settings, then try again.
4. Open HISAAB after installation.

> **Testing preview only:** this build is for testing, not a production or Play Store release. It has not been verified on every Android device.
>
> If updating from the earlier debug preview, Android may require uninstalling it first. Uninstalling deletes local app data, so back up anything important beforehand.

## HISAAB

<p align="center">
  <strong>HISAAB</strong><br>
  <em>Your money, clearly.</em><br>
  <img src="./android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" alt="HISAAB app icon with an off-white H monogram and violet growth arrow on a charcoal background" width="144">
</p>

<p align="center">
  <a href="https://github.com/parthboldhane/Hisaab-Budget-Management-App/actions/workflows/ci.yml">
    <img src="https://github.com/parthboldhane/Hisaab-Budget-Management-App/actions/workflows/ci.yml/badge.svg?branch=master" alt="Flutter CI status">
  </a>
</p>

HISAAB is a practical personal finance and budget management app for recording income, expenses, transfers, savings goals, and spending plans. It gives users a clear view of their finances from a locally stored ledger, without requiring an online account or a backend.

The app is Android-first and offline-first. Financial records, preferences, reports, and review queues are stored on the device. Features described below are based on the current implementation; optional integrations and open product decisions are called out separately.

## Key features

- **First-run experience:** Open directly to Home after local settings load. When no account exists, Home offers an account setup prompt; there is no sign-in or separate onboarding flow.
- **Monthly home dashboard:** View available account balances, income, expenses, net change, daily spending pace, budget progress, savings goal progress, and recent activity. Navigate between months and mask amounts shown on Home.
- **Income, expenses, and transfers:** Add, edit, and explicitly delete transactions. Record category, subcategory, account, payment method, date, status, and notes. Transfers are recorded between two distinct accounts and are not treated as income or expense.
- **Transaction history:** Search the ledger and filter by transaction type, status, source, account, or date. Sort by date and open transaction details.
- **CSV import and export:** Preview and validate a CSV before import, select rows, and review possible duplicates. Imported rows enter a review queue rather than becoming confirmed transactions automatically. Export ledger records to a local CSV file.
- **Insights and history:** Review daily, weekly, monthly, or yearly reports, including period totals, net saved, category breakdowns, spending trends, average daily spend, highest-spending day, fixed/variable expenses, and comparison with the previous period. Reports use confirmed, successful ledger transactions.
- **Budgets and allocation plans:** Set monthly category limits and optional alert thresholds, with optional local Android budget alerts. Create an allocation plan using 50/30/20 as its default, adjust the percentages, and select the income basis. Allocation percentages must total 100%.
- **Savings and recurring plans:** Create savings goals with optional deadlines, record contributions, and track progress. Contributions do not count as income. Recurring plans can be created, edited, paused, or resumed; they are reminders and do not mark transactions as paid.
- **Accounts and classifications:** Create, edit, and archive accounts; manage income/expense categories and subcategories; and manage payment methods. Archived records remain available to preserve historical references.
- **Preferences and access controls:** Select system, light, or dark appearance; choose a default currency (INR, USD, EUR, or GBP) for new accounts; mask amounts on Home; configure local budget alerts; and optionally protect app access with a PIN and device biometrics where available.
- **Optional Android notification capture:** Opt in to notification access, choose source apps, and queue locally parsed transaction candidates for review. Access is checked again after returning from Android settings. Captured notifications do not become confirmed ledger entries without user confirmation.
- **Local backup and restore:** Create a local JSON backup, optionally protect it with a password, validate a selected backup, and explicitly confirm before replacing local data.

SMS capture is not available in the current app: the setting remains policy-gated and off. Manual entry and CSV import remain available without notification access.

## Screenshots

The screenshots below are from the supplied Android app captures. The images are stored in [`screenshots/`](./screenshots/) and shown once each.

### Home and quick entry

<p align="center">
  <img src="./screenshots/Screenshot_20261223-153430_HISAAB.png" alt="Home dashboard with monthly balance, totals, and spending plan" width="240">
  <img src="./screenshots/Screenshot_20261223-153433_HISAAB.png" alt="Quick add sheet with expense, income, and transfer options" width="240">
</p>
<p align="center"><em>Monthly dashboard and spending overview</em> &nbsp; · &nbsp; <em>Quick entry choices</em></p>

### Ledger and insights

<p align="center">
  <img src="./screenshots/Screenshot_20261223-153436_HISAAB.png" alt="Transaction search, filters, CSV actions, and a ledger entry" width="240">
  <img src="./screenshots/Screenshot_20261223-153439_HISAAB.png" alt="Monthly insights with totals, income and expenses, and category breakdown" width="240">
</p>
<p align="center"><em>Transaction history and filters</em> &nbsp; · &nbsp; <em>Period report and spending breakdown</em></p>

### Budgets and account preferences

<p align="center">
  <img src="./screenshots/Screenshot_20261223-153442_HISAAB.png" alt="Budgets screen showing allocation groups, a savings goal, and recurring plans" width="240">
  <img src="./screenshots/Screenshot_20261223-153453_HISAAB.png" alt="Profile screen with theme, account, category, payment method, and currency settings" width="240">
</p>
<p align="center"><em>Allocation plans, savings progress, and recurring reminders</em> &nbsp; · &nbsp; <em>Profile and account preferences</em></p>

### Privacy, tracking, and local files

<p align="center">
  <img src="./screenshots/Screenshot_20261223-153458_HISAAB.png" alt="Privacy preferences for masking, alerts, notification tracking, SMS status, and app lock" width="240">
  <img src="./screenshots/Screenshot_20261223-153500_HISAAB.png" alt="Local data options for CSV export, backup, restore, and local-only storage" width="240">
</p>
<p align="center"><em>Privacy preferences and optional tracking controls</em> &nbsp; · &nbsp; <em>Local export and backup options</em></p>

## Technology stack

| Area | Technologies |
| --- | --- |
| App and language | Flutter 3.47.9 in CI; Dart SDK constraint `^3.13.7` (Dart 3.13.7 in the verified environment) |
| UI | Flutter Material 3 |
| Navigation and state | `go_router`; `flutter_riverpod` |
| Local database | Drift over SQLite, with `sqlite3_flutter_libs`; money values are stored as integer minor units (paise for INR) |
| Android integration | Kotlin platform channel, Android notification-listener service, and native local alerts; Java/Kotlin target 17 |
| Local files and sharing | `path_provider`, `path`, `file_picker`, `share_plus`, `csv` |
| Formatting and identifiers | `intl`, `uuid` |
| Local security and backup encryption | `local_auth`, `crypto`, `encrypt`, `pointycastle` |
| Development and tests | `flutter_test`, `flutter_lints`, `drift_dev`, `build_runner`; Kotlin parser unit tests use JUnit |

The Android module uses Gradle Wrapper 9.3.1, Android Gradle Plugin 9.1.0, and Kotlin Gradle Plugin 2.4.0. CI provisions Android SDK platform 36 and build-tools 36.0.0. The app module takes `minSdk`, `targetSdk`, and `compileSdk` from the installed Flutter Gradle plugin rather than pinning those values directly. Although `flutter_local_notifications` is declared in `pubspec.yaml`, the current Dart application does not import it; notification capture and budget alerts use the Kotlin platform channel and Android APIs.

## Architecture and application workflow

The application separates presentation, domain contracts, application services, and local persistence:

1. Flutter screens collect user actions and read application state through Riverpod providers.
2. Typed Dart services and repository contracts apply validation and finance rules.
3. `DriftHisaabRepository` persists accounts, transactions, budgets, goals, settings, and review candidates in the local Drift database.
4. Home summaries, budgets, and insights are calculated from ledger records rather than separately maintained totals.
5. Android notification events, when enabled, are normalized locally and passed to the candidate review queue. A user must confirm a candidate before it becomes a regular ledger transaction.

The main app navigation uses `go_router` and has five destinations: Home, Transactions, Insights, Budgets, and Profile. Kotlin adapters are used for Android notification access and local alerts.

## Data storage and privacy

- The SQLite database is created in the app's local application-support directory. Core finance flows do not require a network connection, login, cloud sync, backend, or remote database; the Android manifests do not request `INTERNET`. The project contract keeps remote sync, login, backend, and API work out of scope.
- Transaction money is represented in integer minor units. Accounts retain their own currency, while the default currency preference applies to new accounts.
- Notification capture is optional, Android-only, and limited to selected source apps. Parsed activity is queued for review; denied or unavailable access does not block manual entry or CSV import.
- SMS tracking is disabled and policy-gated. The current Android app does not provide an SMS capture workflow.
- The optional app lock stores a salted PIN hash and can offer biometric authentication on supported Android devices. It gates app access but **does not encrypt the local database**.
- When PIN protection is enabled, the app checks the selected background timeout on resume and asks the user to unlock again if that timeout has elapsed.
- CSV exports are unencrypted local files. Backups contain sensitive data and can be created either as plaintext or with a password; validation and explicit confirmation are required before restore. Treat exported files and backups as sensitive.
- Hiding dashboard amounts masks values on Home; it does not conceal all financial data throughout the app.

## Installation and setup

### Prerequisites

- Git
- Flutter 3.47.9 (the version used by CI) and a compatible Dart SDK; `pubspec.yaml` requires Dart `^3.13.7`
- Android SDK and an Android device or configured emulator
- Java 17 or later for Android builds

Check the local Flutter and Android toolchain with:

```sh
flutter doctor -v
```

### Clone and install dependencies

```sh
git clone https://github.com/parthboldhane/Hisaab-Budget-Management-App.git
cd Hisaab-Budget-Management-App
flutter pub get
```

No API keys or backend configuration are needed for the implemented local features. A debug build can be run without release signing credentials.

## How to run and build

Connect an Android device with USB debugging enabled, or start an Android emulator yourself, then run:

```sh
flutter devices
flutter run
```

Build the Android ARM64 debug APK used by the CI workflow:

```sh
flutter build apk --debug --target-platform android-arm64 --android-project-arg=android.injected.build.abi=arm64-v8a --no-pub
```

The APK is written to `build/app/outputs/flutter-apk/app-debug.apk`. A release build requires locally configured Android signing credentials and a keystore; keep those secrets out of source control.

## Project structure

```text
lib/
  app/                 App shell, routes, theme, and theme preference
  core/
    application/       Finance use cases and validation
    data/              Drift database, repository, Android and file adapters
    design/            Colors, spacing, and typography
    domain/            Finance models and service/repository contracts
    widgets/            Shared navigation, layout, and state widgets
  features/
    budgets/            Budgets, allocation plans, savings, recurring plans
    home/               Monthly dashboard
    insights/            Period reports and comparisons
    profile/             Accounts, preferences, security, and local files
    shared/              Finance providers and presentation helpers
    transactions/        Ledger, transaction forms, and CSV import
android/
  app/src/main/kotlin/  Notification listener, parser, and Flutter channel
test/                   Local data, UI integration, and widget tests
screenshots/            Supplied app screenshots embedded in this README
```

## Testing and quality assurance

Run the configured Dart analyzer and Flutter tests:

```sh
flutter analyze
flutter test
```

The tests cover money formatting, local persistence, account and ledger behavior, transfers, candidate review and duplicate handling, budgets and savings, CSV preview/commit, backup validation and restore, notification-access behavior, app lock, navigation, and UI integration. Kotlin unit tests for notification parsing are located under `android/app/src/test/`.

Run the Android parser unit tests from the `android` directory with `gradlew.bat testDebugUnitTest` on Windows or `./gradlew testDebugUnitTest` on macOS/Linux.

**Verification for this README update:** `flutter analyze` completed with no issues, and `flutter test` completed successfully with all 47 tests passing. The Android JUnit task was attempted but could not start because the available Gradle JVM is Java 8; the project requires Java 17 or later. The Android APK build was not run.

## Open decisions and future work

The following are open or require additional validation; they are not claims of completed features or release commitments:

- Validate notification access and capture on supported real Android devices and notification sources.
- Confirm policy eligibility and scope before implementing SMS capture.
- Decide whether the local database should receive an additional encryption layer.
- Finalize product behavior for recurring-plan reminders, savings contributions, budget rollover, and multi-currency reporting.

The implementation and delivery documents track these decisions and the project roadmap; see the links below.

## Author and credits

HISAAB is maintained by [Parth Boldhane](https://github.com/parthboldhane). The project is built with Flutter and the packages listed in [`pubspec.yaml`](./pubspec.yaml), with platform-specific Android integration in Kotlin.

No `LICENSE` file is currently present in the repository. Review the project's licensing status before redistribution or reuse.

## Project documentation

Product scope and contracts:

- [01-product-scope.md](./01-product-scope.md) — product scope, navigation, and product rules.
- [02-user-flows-and-ui-actions.md](./02-user-flows-and-ui-actions.md) — user flows and interactive controls.
- [03-local-app-contract.md](./03-local-app-contract.md) — local service contract and app behavior.
- [04-data-contract.md](./04-data-contract.md) — domain invariants and money rules.
- [05-acceptance-checklist.md](./05-acceptance-checklist.md) — acceptance and integration checklist.
- [06-open-decisions.md](./06-open-decisions.md) — unresolved product and implementation decisions.

Architecture, Android, privacy, and delivery:

- [ARCHITECTURE.md](./ARCHITECTURE.md) — system architecture and module boundaries.
- [DATABASE_SCHEMA.md](./DATABASE_SCHEMA.md) — local database schema and invariants.
- [ANDROID_INTEGRATION.md](./ANDROID_INTEGRATION.md) — Android notification and platform integration boundaries.
- [SECURITY_AND_PRIVACY.md](./SECURITY_AND_PRIVACY.md) — local security, privacy, and backup controls.
- [DESIGN.md](./DESIGN.md) — Flutter design system and screen guidance.
- [DEVELOPMENT_ROADMAP.md](./DEVELOPMENT_ROADMAP.md) — delivery roadmap.
- [PROJECT_ISSUES_AND_FEATURES.md](./PROJECT_ISSUES_AND_FEATURES.md) — implementation audit and tracked issues.
- [AGENT_OWNERSHIP.md](./AGENT_OWNERSHIP.md) — project ownership and handoff rules.
