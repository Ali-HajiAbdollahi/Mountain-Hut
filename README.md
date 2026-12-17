# Mountain-Hut

## License Motivations

We chose GPLv3 because we do not want our code to be reused in proprietary products. As a strong copyleft license, it requires anyone distributing a modified version to release the full source code under the same license. We did not extend this obligation to online services, which is why we preferred GPLv3 over AGPLv3. Our dependencies use permissive licenses (MIT, BSD, Apache 2.0) compatible with GPLv3.

## Project Overview

Mountain-Hut is a web application for managing reservations and services at a mountain hut. It provides functionality for hikers, hut employees and the warden, including account management, reservation creation, modification and cancellation, availability checking, table allocation, staff-assisted bookings and changes, weekly schedules, meal menus, and the registration and monitoring of planned hikes, with the emergency details of overdue parties for the warden.

The application is composed of a Flutter web client and a Node.js backend. The backend exposes a REST API and uses SQLite for persistent data storage.

## Technologies

| Component          | Technology           |
| ------------------ | -------------------- |
| Frontend           | Flutter and Dart     |
| Backend            | Node.js and Express  |
| Database           | SQLite               |
| Backend testing    | Vitest and Supertest |
| Frontend testing   | Flutter Test         |
| API communication  | HTTP and JSON        |
| Session management | Express Session      |

The backend requires Node.js 24. The Flutter client requires a compatible Flutter SDK and Dart SDK 3.11.1 or later within the version range specified in `client/pubspec.yaml`.

## Requirements

Before installing the project, ensure that the following tools are available:

- Git
- Node.js 24 and npm
- Flutter SDK, including Dart
- SQLite support through the project's Node.js dependencies

The commands below assume that the repository has been cloned locally and that the terminal is positioned in the project root directory.

## Installation and Configuration

### 1. Backend installation

Move to the backend directory:

```bash
cd server
```

Install the dependencies:

```bash
npm ci
```

Create the local environment configuration file:

```bash
cp .env.example .env
```

Edit `server/.env` and configure the required environment variables:

```env
PORT=3001
CLIENT_ORIGIN=http://localhost:5173
SESSION_SECRET=replace-with-a-random-secret-at-least-32-characters

MAIL_MODE=disabled
SMTP_HOST=
SMTP_PORT=587
SMTP_SECURE=false
SMTP_USER=
SMTP_PASS=
MAIL_FROM=

OVERDUE_EMAIL_ENABLED=false
OVERDUE_WARDEN_EMAIL=
OVERDUE_CHECK_INTERVAL_MS=60000
```

`SESSION_SECRET` must be replaced with a randomly generated secret containing at least 32 characters.

The application supports two email modes:

- `disabled`: email delivery is disabled.
- `smtp`: email delivery is performed through the configured SMTP server.

For local development, the default `disabled` mode is sufficient. To read the emails without sending them to real mailboxes, run [Mailpit](https://mailpit.axllent.org/) locally and use `MAIL_MODE=smtp`, `SMTP_HOST=localhost`, `SMTP_PORT=1025`, `SMTP_SECURE=false`, `MAIL_FROM=rifugio@mountain-hut.test`; the emails are then shown at http://localhost:8025.

The overdue hiker alerts (MH-24) are configured with three variables:

- `OVERDUE_CHECK_INTERVAL_MS`: how often the server looks for overdue hikes (default: 60000, one minute).
- `OVERDUE_EMAIL_ENABLED`: `true` to also send each alert by email to the warden. The email is sent only when `MAIL_MODE=smtp`; with email disabled, the alerts are still created and shown in the Staff Portal.
- `OVERDUE_WARDEN_EMAIL`: the warden's address, required when `OVERDUE_EMAIL_ENABLED=true` (e.g. `warden@mountain-hut.test` with Mailpit).

### 2. Database

The SQLite schema is in [database/schema.sql](database/schema.sql). To (re)create the local database:

```sh
./database/init.sh   # creates database/mountain_hut.db (ignored by git)
```

If `database/seed.sql` exists, it is loaded after the schema; it contains sample data (development only). The application must run `PRAGMA foreign_keys = ON` on every connection.

**Important:** the initialization script recreates the local database. It should only be used when a fresh database is required. Existing database contents should be backed up before running it.

#### Updating an existing database

A database created before a schema change must be migrated before starting the updated backend: otherwise some queries fail. The scripts in [database/migrations](database/migrations) are numbered and must run once, in order, after the ones already applied. The Sprint 4 migrations, from the repository root:

```sh
sqlite3 database/mountain_hut.db < database/migrations/018_booking_status.sql          # booking status and change history (MH-13, MH-15)
sqlite3 database/mountain_hut.db < database/migrations/019_merge_hike_party.sql        # a single table for the party of a hike
sqlite3 database/mountain_hut.db < database/migrations/020_warden_role.sql             # warden role
sqlite3 database/mountain_hut.db < database/migrations/021_hike_resolutions.sql        # notices when an overdue hiker comes back (MH-24)
sqlite3 database/mountain_hut.db < database/migrations/022_user_emergency_contact.sql  # hiker notes and emergency contact (MH-25)
```

A migration that has already been applied stops with an error (for example `duplicate column name`) and changes nothing. A fresh database created with `init.sh` already has the latest schema and needs no migration. The Docker container of Release 2 uses a new volume and needs no migration.

### 3. Frontend installation

Open a separate terminal and move to the Flutter client directory:

```bash
cd client
```

Install the Flutter dependencies:

```bash
flutter pub get
```

## Running the Application

The backend and frontend must run simultaneously in separate terminals.

### Starting the backend

From the `server` directory, start the application with:

```bash
npm start
```

For development, the following command enables Node.js watch mode:

```bash
npm run dev
```

The backend listens on port `3001` by default. Its API base URL is:

```text
http://localhost:3001/api
```

### Starting the Flutter web client

From the `client` directory, run:

```bash
flutter run -d chrome \
  --web-hostname localhost \
  --web-port 5173 \
  --dart-define=API_BASE_URL=http://localhost:3001/api
```

The client is then available at:

```text
http://localhost:5173
```

Without Chrome installed (`No supported devices found with name or id matching 'chrome'`), serve the client and open the same address in any browser:

```bash
flutter run -d web-server \
  --web-hostname localhost \
  --web-port 5173 \
  --dart-define=API_BASE_URL=http://localhost:3001/api
```

After a change to the code, press `R` in the terminal and reload the page.

The `API_BASE_URL` build-time variable specifies the backend API endpoint. The backend's `CLIENT_ORIGIN` configuration must correspond to the address used by the frontend.

## Running with Docker (Release 2)

The whole system (Node.js backend, Flutter web app and SQLite database) runs in a single container.

- Docker image: [`nicolecaldarazzo/mountain-hut:release2`](https://hub.docker.com/r/nicolecaldarazzo/mountain-hut)
- Source code: [github.com/Ali-HajiAbdollahi/Mountain-Hut](https://github.com/Ali-HajiAbdollahi/Mountain-Hut)

### 1. Requirements

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) (Windows, macOS) or Docker Engine (Linux), installed and running ("Engine running" in Docker Desktop).
- The file `secrets.env`, which contains the session secret (`SESSION_SECRET`). It is delivered separately, in `Team05-secrets.zip`, which is in the "Elaborati" section of student s359752.

### 2. Start the system

1. Download `Team05-secrets.zip` from the "Elaborati" section of s359752 and extract `secrets.env` into any folder.
2. Open a terminal **in that folder.**
3. If you have already run Release 1, remove its container, which has the same name (its data is kept): `docker rm -f mountain-hut`.
4. Download and start the container:

```bash
docker pull nicolecaldarazzo/mountain-hut:release2
docker run --name mountain-hut -p 3001:3001 -p 8025:8025 --env-file secrets.env -v mountainhut-data-r2:/data nicolecaldarazzo/mountain-hut:release2
```

5. Wait for `API listening on port 3001`, then open **http://localhost:3001** in the browser.
6. The emails sent by the system (booking confirmation, change and cancellation, password reset, overdue hikes) are collected by [Mailpit](https://mailpit.axllent.org/), included in the container: open **http://localhost:8025** to read them.

If `secrets.env` is in another folder, pass its full path: `--env-file C:\path\to\secrets.env`.

On the first start the database is created from `database/schema.sql` and `database/seed.sql`, with the test accounts listed in [Test Accounts and Sample Data](#test-accounts-and-sample-data) and three meal slots in the coming days: tomorrow lunch (12:00–13:00), tomorrow dinner (19:00–20:30) and lunch in three days. The data is kept in the Docker volume `mountainhut-data-r2`.

The first start also adds sample reservations and hikes, to try the Sprint 4 stories at once:

| Sample data                                                                                   | Where to see it                                                                                          |
| --------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| Marco, lunch in three days, 4 people                                                          | As Elena or the warden: change it (MH-13); as Marco: read the email (MH-14), or change it up to 48 hours before the meal (MH-06) |
| Marco, dinner tomorrow, 2 people                                                              | As the warden: cancel it (MH-15); then, as Marco, see it as cancelled and read the email (MH-14)         |
| Rossi Group (temporary guest), lunch tomorrow, 6 people                                       | As Elena or the warden, in the reservations of the day                                                   |
| Marco's hike to Rifugio Jervis, overdue by about two hours, with waypoints and a party of three | As the warden: overdue alert (MH-24) and emergency details, with Marco's notes and emergency contact (MH-25) |
| Sara's hike to Monte Granero, in progress                                                     | As Elena or the warden, among the active hikes (MH-21)                                                   |

These dates are computed when the database is created: before a demonstration, start from a clean database (see [Stop, restart, reset](#3-stop-restart-reset)).

To use two accounts at the same time (e.g. Elena and Marco), use a normal window and a private/incognito window: in the same browser window, a new sign-in replaces the previous one.

### 3. Stop, restart, reset

| Action                         | Command                                                                                                          |
| ------------------------------ | ---------------------------------------------------------------------------------------------------------------- |
| Stop                           | `Ctrl+C` in the terminal, or `docker stop mountain-hut`                                                      |
| Start again (the data is kept) | `docker start -a mountain-hut`                                                                                 |
| Start from a clean database    | `docker rm -f mountain-hut`, then `docker volume rm mountainhut-data-r2`, then the `docker run` command again |

### 4. Options

- **Another port:** if port 3001 is busy, use e.g. `-p 8080:3001 -e CLIENT_ORIGIN=http://localhost:8080` and open `http://localhost:8080`. `CLIENT_ORIGIN` must match the address in the browser, otherwise sign-in is refused ("Origin not allowed").
- **Emails:** by default the emails go to the Mailpit inbox inside the container (http://localhost:8025); they are not delivered to real mailboxes. To send real emails through another SMTP server, add to `secrets.env`: `START_MAILPIT=false`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASS`, `MAIL_FROM`. To disable emails, add `MAIL_MODE=disabled`.

### 5. Building the image

From the repository root:

```bash
docker build -t nicolecaldarazzo/mountain-hut:release2 .
docker push nicolecaldarazzo/mountain-hut:release2
```

The `Dockerfile` compiles the Flutter web app (`flutter build web --release --dart-define=API_BASE_URL=/api`) and serves it from the Node.js backend on the same port. On the first start, `server/scripts/start-docker-server.js` creates the database in the `/data` volume. The `.dockerignore` file keeps `.env` files, local databases, `node_modules` and build caches out of the image.

### 6. Previous release (Release 1)

The image of Release 1, with the stories of Sprints 1 and 2, is still available: [`nicolecaldarazzo/mountain-hut:release1`](https://hub.docker.com/r/nicolecaldarazzo/mountain-hut). It uses the same `secrets.env`, ports and options as Release 2, but its own volume, `mountainhut-data`:

```bash
docker rm -f mountain-hut
docker pull nicolecaldarazzo/mountain-hut:release1
docker run --name mountain-hut -p 3001:3001 -p 8025:8025 --env-file secrets.env -v mountainhut-data:/data nicolecaldarazzo/mountain-hut:release1
```

The two releases cannot run at the same time, because they use the same container name and ports. Do not start one release with the volume of the other: the database schema is different.

## Testing

The project includes automated unit and integration tests for both the backend and the Flutter client, and end-to-end tests that run the client against the backend.

### Backend tests

All backend tests:

```bash
cd server
npm test
```

Unit tests only:

```bash
npm run test:unit
```

Integration tests only:

```bash
npm run test:integration
```

The backend test suite uses Vitest. Integration tests use Supertest to exercise HTTP endpoints.

Each integration test context creates a fresh SQLite database in memory using the project schema. Email delivery is replaced with a fake mail service, so tests do not require an external SMTP server.

The shared test fixtures use the following password:

```text
password123
```

This password is reserved for automated test fixtures and must not be considered a production credential.

### Flutter tests

All Flutter tests:

```bash
cd client
flutter test
```

The Flutter test suite is organized into unit and integration tests:

```bash
flutter test test/unit
flutter test test/integration
```

The unit tests verify individual client components and application logic. The integration tests cover the main application stories and their interactions with the client-side infrastructure.

### End-to-end tests

The end-to-end tests in `client/e2e_test/` run the real Flutter application against the real backend, one file per user story. Each test interacts with the application as a user would and then verifies the result through the API.

Two terminals are required.

Terminal 1, from the repository root, starts the backend on a fresh temporary database:

```bash
cd server
npm run start:e2e
```

This database is created from `database/schema.sql` and `database/seed.sql` at every start; the development database is not modified and email delivery is disabled. Overdue hikes (MH-24) are checked every second instead of every minute. Port `3001` must be free, so the development backend must be stopped first. Port `3002` must be free too: the script uses it for a test-only helper that writes hikes already overdue into the E2E database (the API refuses departures in the past). Stop the backend with `Ctrl+C` when the tests have finished.

Terminal 2, from the repository root, runs all the stories in Chrome:

```bash
cd client
bash e2e_test/run_e2e_chrome.sh
```

The script requires Chrome, Flutter and Node.js. It downloads the ChromeDriver version matching the installed Chrome into `client/.dart_tool/`, serves the application on port `5173` (the origin allowed by the backend) and runs the stories one after the other. The run ends with `All E2E files passed.` or with the list of the failing files.

Alternatively, the same tests can run on the Windows desktop application, which requires Windows Developer Mode and Visual Studio with the "Desktop development with C++" workload:

```bash
cd client
bash e2e_test/run_e2e.sh
```

On Windows, the `bash` commands must be run from Git Bash. From PowerShell, use `& "C:\Program Files\Git\bin\bash.exe" e2e_test/run_e2e_chrome.sh` instead.

If a Chrome run stops with `Timed out receiving message from renderer`, the browser failed to start: run the script again.

### Test coverage

Coverage is measured on the unit and integration tests together. The end-to-end tests run in the browser and are not included.

**Backend** (from the `server` folder):

```bash
cd server
npm ci
npm run coverage
```

The summary (statements, branches, functions, lines) is printed at the end, for the whole server code except the tests, the scripts and `index.js`. A detailed report, line by line, is written to `server/coverage/index.html`. To measure only one kind of test, add the folder: `npm run coverage -- tests/unit` or `npm run coverage -- tests/integration`.

**Frontend** (from the `client` folder):

```bash
cd client
flutter test --coverage
node -e "const t=require('fs').readFileSync('coverage/lcov.info','utf8');let f=0,h=0;for(const l of t.split('\n')){if(l.startsWith('LF:'))f+=+l.slice(3);if(l.startsWith('LH:'))h+=+l.slice(3)}console.log((100*h/f).toFixed(1)+'% ('+h+'/'+f+' lines)')"
```

`flutter test --coverage` writes `client/coverage/lcov.info`; the second command prints the line coverage (Flutter measures lines only). To measure only one kind of test, use `flutter test test/unit --coverage` or `flutter test test/integration --coverage`. The VS Code extension *Coverage Gutters* can show covered and uncovered lines from the same file.

Coverage reports are generated locally and are not committed (`coverage/` is ignored by git).

## Code Quality and Technical Debt

The code is analyzed with [SonarQube Cloud](https://sonarcloud.io/project/overview?id=Ali-HajiAbdollahi_Mountain-Hut). The GitHub Actions workflow [`.github/workflows/sonarcloud.yml`](.github/workflows/sonarcloud.yml) runs on every push to `develop` and `main` and on every Pull Request: it runs the backend and Flutter tests, produces the coverage reports and sends the analysis of both the backend and the Flutter client to SonarCloud. The analysis settings (sources, tests, exclusions, coverage reports) are in [`sonar-project.properties`](sonar-project.properties).

Every Pull Request must pass the **Sonar way** quality gate on new code (ratings A, coverage ≥ 80%, duplicated lines ≤ 3%, security hotspots reviewed). The result is shown directly in the Pull Request.

How the team identifies, prioritizes, pays back and tracks technical debt is described in [TD_strategy.md](TD_strategy.md).

## Test Accounts and Sample Data

The development seed file, `database/seed.sql`, defines the following sample user profiles:

| Email             | Password        | Role     | Account status                                         |
| ----------------- | --------------- | -------- | ------------------------------------------------------ |
| `elena@hut.it`  | `password123` | Employee | Can sign in (Staff Portal)                             |
| `marco@mail.it` | `password123` | Hiker    | Can sign in                                            |
| `sara@mail.it`  | `password123` | Hiker    | Can sign in                                            |
| `luca@mail.it`  | —              | Hiker    | Profile created by an employee; no password configured |
| `warden@hut.it` | `password123` | Warden   | Can sign in (Staff Portal, cancellations and emergency details) |

The seed file stores only password hashes and salts; the login password of the sample accounts is `password123`. These accounts are available in the development database (`database/init.sh`), in the end-to-end backend (`npm run start:e2e`) and in the Docker container.

A development database created before the warden was added to the seed can get the same account with:

```sh
sqlite3 database/mountain_hut.db "INSERT INTO users (name, email, phone, role, password, salt)
  SELECT 'Walter Warden', 'warden@hut.it', '3331110001', 'warden', password, salt FROM users WHERE uID = 1;"
```

The seed also contains sample data for the Sprint 4 stories:

- Marco has notes ("Registered mountain guide") and an emergency contact (Giulia Bianchi, 3339990000), shown to the warden when one of his hikes is overdue (MH-25).
- Booking MH-4 (Luca, lunch on 1 November) was changed by Elena after it was made (MH-13).
- Booking MH-6 (Marco, lunch on 2 November) was cancelled by the staff with a reason (MH-15): it holds no table, and Marco still sees it as cancelled (MH-14).

All the seed slots are in the past; the Docker container adds future slots, reservations and hikes on its first start (see [Running with Docker](#running-with-docker-release-2)). In the end-to-end backend, a hike that is already overdue can be created for any account with `curl -X POST http://localhost:3002/overdue-hikes -H 'content-type: application/json' -d '{"email":"marco@mail.it","destination":"Rifugio Jervis","minutesLate":150}'`.

Luca's profile represents a hiker registered by an employee without an initial password. This profile cannot be used to log in until the account credentials are configured through the application's supported registration process.

These accounts and records are intended exclusively for development and demonstration purposes.

## Application Architecture

### Flutter Client

The frontend is organized by functional features, with shared application components grouped under `core`.

The `core` directory contains functionality used across multiple features:

- `constants`: application-wide constants.
- `errors`: exception and failure handling.
- `layout`: responsive application layout.
- `navigation`: application navigation components.
- `network`: HTTP client configuration, API endpoints, and backend communication.
- `theme`: colors, typography, and application theme.
- `utils`: shared utilities, including debouncing and validation.

The `features` directory separates the application into functional areas:

| Feature          | Responsibility                                                                 |
| ---------------- | ------------------------------------------------------------------------------ |
| `account`      | User account and profile pages                                                 |
| `auth`         | Registration (with optional notes and emergency contact), login, password management, and authentication state |
| `booking`      | Reservation creation and booking-related interfaces                            |
| `explore`      | Exploration and introductory application pages, meal times and menus           |
| `hike_registration` | Registration of a planned hike by a hiker, with the party size and members, and confirmation of safe arrival or cancellation |
| `hiker_portal` | Hiker reservation overview and reservation management, with the changes and cancellations made by the staff |
| `staff_portal` | Employee dashboard, slot management, weekly schedule copy, menus, hiker lookup, staff-assisted bookings, occupancy dashboard, reservation list with filters, changes and cancellations, active hikes with their party, overdue hiker alerts (pop-up, badge and list), and the emergency details of an overdue hike for the warden |

Features that require data persistence or backend communication use separate data, domain, and presentation layers where applicable. This separation helps isolate user interface components from application logic and API communication.

### Node.js Backend

The backend follows a layered architecture that separates HTTP routing, business logic, and database access.

| Directory or file | Responsibility                                                       |
| ----------------- | -------------------------------------------------------------------- |
| `dao/`          | Data Access Objects responsible for database queries and persistence |
| `domain/`       | Domain-level logic, validation, time handling, and table allocation  |
| `middleware/`   | Request middleware, including authentication and error handling      |
| `routes/`       | REST API endpoint definitions                                        |
| `services/`     | Application and business logic                                       |
| `mail/`         | Email content: booking confirmation, booking change, password reset, overdue hike alert to the warden |
| `scripts/`      | Start-up of the backend for the Docker container and for the end-to-end tests |
| `tests/`        | Automated unit and integration tests                                 |
| `db.js`         | SQLite database initialization and connection management             |
| `app.js`        | Express application configuration                                    |
| `index.js`      | Backend application entry point                                      |
| `errors.js`     | Application error definitions                                        |

The backend is responsible for enforcing application rules, validating incoming requests, managing user sessions, coordinating reservation operations, and maintaining database consistency.

## Main Functionalities

The implemented functionality is organized around the following user stories.

**Sprint 1**

| ID    | User story                 | Main functionality                                                                                                                                                                                                                         |
| ----- | -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| MH-01 | Book a table               | Allows hikers to create reservations, subject to booking rules, available capacity, and table allocation constraints.                                                                                                                      |
| MH-02 | Define slot capacity       | Allows employees to define service time slots and configure the tables and seating capacity available for each slot. Slots start and end on the same day and cannot overlap; the table layout of another slot of the day can be reused. |
| MH-03 | Receive confirmation       | Provides booking confirmation notifications and handles email delivery outcomes.                                                                                                                                                           |
| MH-04 | Check availability         | Allows users to check available capacity for a selected date, time slot, and party size.                                                                                                                                                   |
| MH-05 | Specify party requirements | Allows hikers to provide dietary requirements, allergies, and additional information associated with a reservation, each for a subset of the party.                                                                                       |
| MH-06 | Change a booking           | Allows hikers to change the date, time, party size, or requirements of their reservations up to 48 hours before the meal. A party size change is treated as a new booking (tables assigned again), and every change is notified by email. |
| MH-07 | Reserve for an hiker       | Allows employees to reserve for existing, new, or temporary hikers until the slot starts. New full profiles get a random password that must be changed at the first sign-in; passwords can be recovered by email (link valid 24 hours).  |

**Sprint 2**

| ID    | User story               | Main functionality                                                                                                                                                                                       |
| ----- | ------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| MH-08 | Cancel a booking         | Allows hikers to cancel their reservations at any time; the seats are released and offered to other guests.                                                                                              |
| MH-09 | Repeat a weekly schedule | Allows employees to copy all the slots and table layouts of a week into another week. A week that already has slots is completely replaced, after confirmation, unless it has reservations.             |
| MH-10 | Define menus             | Allows employees to write the menu of each slot as free text with basic formatting (bold, italic, font size, item lists and sub-items), and to reuse and change menus of previous slots and days.      |
| MH-20 | Register a hike          | Allows signed-in hikers to register a planned hike before departure: destination, route, intermediate passage points, departure time, and expected return time.                                          |
| MH-11 | View meal details        | Allows every user, without signing in, to see the meal times of a day and the formatted menu of each slot.                                                                                              |
| MH-21 | View active hikes        | Allows employees to see the hikers currently on a hike (departed and not yet returned), with destination, route, passage points, and expected return time; the list refreshes automatically.             |

**Sprint 3**

| ID    | User story              | Main functionality                                                                                                                                                                                                                                  |
| ----- | ----------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| MH-12 | Monitor occupancy       | Allows employees to see the booked and remaining seats of every slot of a day, a week or a month.                                                                                                                                                   |
| MH-22 | Confirm safe arrival    | Allows hikers to mark their hike as safely completed; a hike that has not started yet can be cancelled in the same way. The hike then leaves the active hikes and its overdue alerts are closed.                                                   |
| MH-23 | Register party members  | Allows hikers to give, optionally, the party size and the name and phone of some or all of the members when registering a hike. Employees see the party of each active hike ("View party").                                                       |
| MH-24 | Identify overdue hikers | Alerts employees when a hiker has not confirmed the return 2 hours after the expected return time, and again every hour until 6 hours: a pop-up in the Staff Portal, a badge and a list of overdue hikers, and an optional email to the warden.   |

**Sprint 4**

| ID    | User story               | Main functionality                                                                                                                                                                                                                                          |
| ----- | ------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| MH-13 | Change a reservation     | Allows employees and the warden to change the party size, the requirements and the slot of a reservation until its meal starts. The tables are assigned again (automatically, or chosen by the staff in the same slot), the change is recorded with its author and time, and the hiker is notified by email.     |
| MH-15 | Cancel a reservation     | Allows the warden to cancel a reservation, with an optional reason. Its seats are released, and the reservation stays in the history as cancelled. The staff can list the reservations of a day, filtered by status.                                   |
| MH-14 | Receive updates          | Notifies hikers by email when the staff changes or cancels their reservation; My Bookings shows the reservation as modified or cancelled, with the reason of a cancellation.                                                                              |
| MH-25 | Access emergency details | Allows the warden to open the emergency details of an overdue hike: route, passage points, times, party members with their phones, and the contacts, notes and optional emergency contact the hiker gave at registration. Overdue hikes are highlighted. |

Each user story is covered by backend unit and integration tests, corresponding Flutter unit and integration test files, and end-to-end tests (MH-20 and MH-21 share one end-to-end test file, `mh20_mh21_hike_monitoring_test.dart`).

## Database

The application uses SQLite as its relational database.

The database schema is defined in `database/schema.sql`, while `database/seed.sql` provides development sample data.

The main entities include:

- Users and their roles (hiker, employee, warden), with the optional notes and emergency contact of a hiker.
- Service time slots.
- Tables and their seating capacity.
- Reservations and their table allocations, with their status (active or cancelled) and change history (who and when).
- Reservation requirements.
- Slot menus.
- Planned hikes, their intermediate passage points and their party members.
- Overdue hike alerts and their acknowledgements.
- Password reset tokens (only their hash is stored).

The database enforces relational constraints through primary keys, foreign keys, uniqueness constraints, and validation rules. Foreign-key enforcement must be enabled on every database connection.

## Project Structure

```text
Mountain-Hut/
├── .github/workflows/       GitHub Actions workflow for the SonarCloud analysis
├── client/                  Flutter frontend
│   ├── lib/
│   │   ├── core/            Shared application components
│   │   └── features/        Feature-based application modules
│   ├── test/
│   │   ├── unit/            Flutter unit tests
│   │   ├── integration/     Flutter integration tests
│   │   └── helpers/         Shared test utilities
│   ├── e2e_test/            End-to-end tests and run scripts
│   │   └── helpers/         Shared end-to-end test utilities
│   ├── test_driver/         Entry point used by flutter drive
│   └── pubspec.yaml
│
├── server/                  Node.js backend
│   ├── dao/                 Database access
│   ├── domain/              Domain logic and validation
│   ├── middleware/          Authentication and error handling
│   ├── routes/              REST API endpoints
│   ├── services/            Business logic
│   ├── mail/                Email-related components
│   ├── scripts/             Backend start-up for Docker and for the end-to-end tests
│   ├── tests/
│   │   ├── unit/            Backend unit tests
│   │   ├── integration/     Backend integration tests
│   │   └── helpers/         Shared test utilities
│   ├── app.js
│   ├── db.js
│   ├── index.js
│   └── package.json
│
├── database/                SQLite schema, seed and initialization script
│   └── migrations/          Scripts that updated existing databases to new schema versions
├── docs/                    API documentation
├── Dockerfile               Image with the whole system (backend, web app, Mailpit)
├── sonar-project.properties SonarCloud analysis settings
├── TD_strategy.md           Technical debt management strategy
├── LICENSE.md
└── README.md
```
