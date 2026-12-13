# CyberSentinel: Complete Setup and Run Guide

This is the handoff guide for setting up CyberSentinel on a clean computer.
The primary workflow below is Windows with Flutter Web in Chrome and the local
FastAPI backend. A Windows desktop workflow and macOS notes are also included.

The project is made of two separate checkouts:

```text
CyberSentinel\
  cybersentinel\       Flutter client
  cybersentinel_api\   FastAPI backend
  RUNNING_GUIDE.md
```

Keep both folders together and use matching frontend/backend revisions. The
GitHub project stores the Flutter client and API on separate branches of the
same remote. See the [Flutter README](README.md) and [API README on the backend
branch](https://github.com/hammad-umt/cybersentinel-final/blob/backend/README.md)
for component-specific details.

## 1. What you need

For the basic app and sign-in screen:

- Git, Windows 10/11, internet access, and Google Chrome.
- Flutter stable with Dart 3.
- Python 3.12 (the API requirements specify this version).
- A Supabase project configured for this application, plus a test account.
- For the native Windows desktop build: Visual Studio 2022 with the **Desktop
  development with C++** workload and the Windows SDK.

Additional setup is required for all backend features:

- The matching Supabase database schema, authentication settings, and row-level
  security policies. Ask the project maintainer for the correct Supabase
  project/migrations if these are not already provisioned. Do not apply
  migration files just because they are present; in particular, the capture
  session SQL is explicitly marked as future work.
- Wireshark with TShark, dumpcap, and Npcap for packet capture on Windows. The
  app can open without these; live capture needs them on the computer running
  the API.
- Optional provider credentials for AI Analyst and external threat-intelligence
  integrations.

Install Flutter and Python from their official sources. During Flutter setup,
run `flutter doctor`; Android tooling is not needed for the Chrome workflow.
Installing Wireshark/Npcap is only necessary if you need to capture traffic.

## 2. Get the project files

Clone the matching branches from the project remote. Run these commands from
the directory where you want the project folders:

```powershell
git clone --branch completion/end-to-end https://github.com/hammad-umt/cybersentinel-final.git cybersentinel
git clone --branch backend https://github.com/hammad-umt/cybersentinel-final.git cybersentinel_api
```

The branches have different repository contents: `completion/end-to-end` is the
Flutter client and `backend` is the FastAPI service. If the project owner gives
you an archive instead, obtain both folders and preserve the structure above.

Extract to a short path such as `C:\CyberSentinel`. Avoid deeply nested folders:
Windows path-length limits can break Python virtual environments and package
installation.

Do not pass around another student's local configuration. Exclude these from
archives or commits:

- `cybersentinel\config\dev.json`
- `cybersentinel_api\.env`
- Python virtual environments (`venv`, `.venv`), Flutter build output, and
  `.dart_tool`
- Credentials, private keys, packet captures, scan uploads, or generated
  reports

The checked-in Flutter template and lock files are safe to share; local
configuration and credentials are not.

## 3. Configure Supabase and Flutter

Ask the project owner for a Supabase project intended for student/development
use and confirm it has this application's schema, auth settings, and at least
one test user. Do not use a production service-role key.

Open PowerShell and prepare the Flutter configuration:

```powershell
Set-Location C:\CyberSentinel\cybersentinel
Copy-Item .\config\dev.example.json .\config\dev.json
notepad .\config\dev.json
```

Edit `dev.json` using your own Supabase project's values:

```json
{
  "SUPABASE_URL": "https://YOUR_PROJECT.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "YOUR_SUPABASE_PUBLISHABLE_KEY",
  "API_BASE_URL": "http://127.0.0.1:8000",
  "DESKTOP_BACKEND_MODE": "external"
}
```

The example above is the minimum configuration for Flutter Web. Keep the
publishable key in the Flutter client; **never** put a Supabase service-role
key, JWT secret, or provider API key here. The other desktop backend fields in
the template are for a managed native backend and are not needed for Chrome.

`dev.json` is intentionally ignored by Git. It must exist on each computer
where the client is run.

## 4. Configure and install the API

Open a **second** PowerShell window:

```powershell
Set-Location C:\CyberSentinel\cybersentinel_api
py -3.12 --version
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install --upgrade pip
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

If PowerShell says the `py` launcher cannot find Python 3.12, install Python
3.12 and reopen PowerShell. If virtual-environment creation or package
installation fails with a Windows path-length error, move/extract the project
to a shorter path such as `C:\CyberSentinel`; a virtual environment can also be
created at a short path, for example `C:\venvs\cybersentinel-api`.

Create the API environment file from the safe template, then replace the
placeholders with values from the Supabase/project administrator:

```powershell
Copy-Item .\.env.example .\.env
notepad .\.env
```

The template has blank optional integrations. Add credentials only for
providers you have access to:

```dotenv
GROQ_API_KEY=YOUR_GROQ_KEY
VIRUSTOTAL_API_KEY=YOUR_VIRUSTOTAL_KEY
ABUSEIPDB_API_KEY=YOUR_ABUSEIPDB_KEY
```

The API reads `.env` at startup. Never commit or distribute it. Keep
`REQUIRE_DATABASE=true` for a normal configured run. Without the matching
Supabase schema and credentials, authenticated data workflows will not work.

For a **local UI/backend smoke test only**, it is possible to start the API
without a database by setting `REQUIRE_DATABASE=false` in `.env`. This is a
degraded mode: it does not provision demo data, a Supabase account, or make
database-backed features functional. Do not use this setting for production or
expose the development service to a network.

## 5. Start and check the API

In the API PowerShell window:

```powershell
Set-Location C:\CyberSentinel\cybersentinel_api
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Leave this window open. The bind address `127.0.0.1` keeps the development API
on the local computer.

In a third PowerShell window, check that it responds:

```powershell
curl.exe http://127.0.0.1:8000/health
curl.exe http://127.0.0.1:8000/ready
```

`/health` should return `{"status":"alive"}`. `/ready` gives more detail about
database configuration, model artifacts, and optional AI configuration. A
`degraded` state can indicate an optional AI provider is not configured;
`not_ready` means a required service or model is unavailable. Interactive API
documentation is at <http://127.0.0.1:8000/docs>.

If port 8000 is already in use, identify the owner before stopping it. Use
another loopback port (for example 8001) if the listener is a Windows system or
developer-tool process; update Flutter's `API_BASE_URL` and the API run command
to use the same port.

## 6. Start the Flutter app in Chrome

In the Flutter PowerShell window, start the web server:

```powershell
Set-Location C:\CyberSentinel\cybersentinel
flutter doctor
flutter pub get
flutter run -d web-server --web-port=5000 --dart-define-from-file=config/dev.json
```

Keep this window open. Once Flutter says the app is being served, open Chrome
and go to <http://localhost:5000>. The API's `CORS_ORIGINS` must include the
exact frontend origin (`http://localhost:5000`); restart the API after changing
`.env`.

You can also let Flutter launch Chrome directly with
`flutter run -d chrome --web-port=5000 --dart-define-from-file=config/dev.json`.
If Chrome's temporary profile fails to launch, use the `web-server` command
above and open the URL manually.

The app should show the login workflow. Sign in with an account already
provisioned in the configured Supabase project. Creating a new account is
available only if Supabase and the application allow self-registration.

### Native Windows desktop

Install the Visual Studio workload listed above, then run from the Flutter
checkout:

```powershell
flutter devices
flutter run -d windows --dart-define-from-file=config/dev.json
```

The API still runs separately on `127.0.0.1:8000`. The Windows desktop capture
setup can request elevated Npcap access after the user explicitly authorizes
local capture. Approve the Windows UAC prompt only if you intend to enable live
capture. The web build cannot display a native UAC prompt; for Chrome, grant
capture access to the account running the API and use the setup screen's test
probe.

### Normal shutdown

- In the Flutter window, press `q` to stop the app.
- In the API window, press `Ctrl+C` to stop the backend.

## 7. Optional packet capture setup

Capture tools are installed on the computer running the API, not inside the
browser. In the Windows desktop app, open **Packet Tracing** and follow
**Network Capture Setup**. With the user's consent, choose **Install Wireshark
and Npcap** or install Wireshark from its official download page. Keep Npcap
enabled and leave its administrator-only restriction disabled if the local
account should capture without running the whole app as administrator. Windows
may show a UAC prompt for the driver change.

After installation, refresh setup and choose **Request permission and verify**
in the Windows desktop app, or run the test probe. The app checks the selected
interface itself; setup must report capture access verified before live
capture is ready. To check that Wireshark tools are on PATH, run:

```powershell
tshark -D
```

If that command is not found, refresh setup or set the API's
`TSHARK_EXECUTABLE` and `DUMPCAP_EXECUTABLE` values to the full paths of the
Wireshark binaries. Select an interface belonging to your own machine/network.
Only capture traffic you are authorized to inspect.

## 8. Validate the handoff

From `cybersentinel`, with Flutter dependencies restored:

```powershell
flutter analyze
flutter test
```

From `cybersentinel_api`, with its virtual environment active or using its
Python executable directly:

```powershell
.\.venv\Scripts\python.exe -m pytest -q
```

The exact full test suite can require local services, schema, or environment
variables. A basic import smoke test is:

```powershell
.\.venv\Scripts\python.exe -c "from app.main import app; print(app.title)"
```

On the current source snapshot, `flutter analyze` reports 125 existing
diagnostics (including warnings and informational style notices), so it exits
with a non-zero status. Treat that as a known baseline, not a clean analysis
result; review newly introduced diagnostics separately.

## 9. Common problems

| Symptom | What to check |
| --- | --- |
| Startup reports missing authentication configuration | Run Flutter with `--dart-define-from-file=config/dev.json`; confirm the URL/key are real values and not template placeholders. |
| Browser reports CORS errors | Confirm the frontend is at `http://localhost:5000`, `CORS_ORIGINS` in API `.env` matches exactly, and restart the API. |
| API connection refused | Start the API first; check port 8000, then make `API_BASE_URL` match the API bind address and port. |
| API reports address already in use on port 8000 | Run `netstat -ano | findstr ":8000"` and inspect the owning PID before stopping anything. If the owner is `System` or cannot be resolved to a process, use another API port and update `API_BASE_URL`; do not try to kill a Windows system PID. |
| Flutter web server reports address already in use on port 5000 | Stop the previous Flutter web-server run with `q` or use `--web-port=5001`; if changed, update `CORS_ORIGINS` in the API `.env` to the exact new origin and restart the API. |
| API fails to import `requests` | Re-run `.\.venv\Scripts\python.exe -m pip install -r requirements.txt` from `cybersentinel_api`. `requests` is included in the requirements. |
| Supabase sign-in fails | Check network access, Supabase URL/key, account status, Auth configuration, and whether the account belongs to this project. |
| Backend returns missing table/column errors | The Supabase schema and API/frontend revisions do not match. Ask the project owner for the correct migration set; do not guess at SQL changes. |
| Capture cannot find an interface or says permission is unverified | Confirm TShark, dumpcap, and Npcap are detected; select the correct adapter; grant capture consent; then request Windows permission or run the bounded probe. Restart the API after changing its executable paths. |
| Flutter Chrome device reports a missing `blob_storage` directory | Use `flutter run -d web-server --web-port=5000 --dart-define-from-file=config/dev.json`, then open `http://localhost:5000` manually in Chrome. |
| API prints a scikit-learn `InconsistentVersionWarning` | The current artifacts report scikit-learn 1.9.0 while `requirements.txt` pins 1.6.1. The API can start, but confirm with the maintainer that the model artifacts and library version are compatible before relying on model output. |
| Flutter says an icon is missing or `IconData` cannot be extended | Run `flutter pub get` using the provided `pubspec.lock`; do not manually upgrade dependencies. |
| Packages fail with path-too-long errors | Extract to a shorter directory such as `C:\CyberSentinel`; if needed, put the Python venv under `C:\venvs`. |

## 10. Notes for macOS

The Flutter README documents the managed macOS sidecar workflow. It requires
Xcode command-line tools, Python 3.12, a backend virtual environment, TShark,
and packet-capture permissions. On macOS, set
`DESKTOP_BACKEND_MODE` to `managed_source` and set
`DESKTOP_BACKEND_PYTHON` and `DESKTOP_BACKEND_WORKDIR` to valid local paths,
then run from `cybersentinel`:

```bash
flutter pub get
flutter run -d macos --dart-define-from-file=config/dev.json
```

The main Windows walkthrough uses Chrome and a separately running backend.
Windows desktop is also covered above. Android and iOS require their platform
toolchains and should be validated separately before promising them in a
handoff.
