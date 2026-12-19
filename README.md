# Case Link

The front end follows a minimalist monochrome design: black, white, sharp
corners, and Playfair Display, Source Serif 4 and JetBrains Mono type.

One fraud gang hurts many people, but each victim files alone. This system
links complaints by shared phones, accounts, UPI IDs and sites, then builds one
case file where every finding points to a source line. On 50 synthetic
complaints it finds **3 networks** and leaves **6 unlinked**.

It is a layer that complements the I4C Suspect Registry and Samanvaya platform,
not a replacement. Its focus is reading unstructured evidence, showing why
cases are linked, and producing a reviewable case file.

- Front end: **Flutter** (Dart)
- Back end: **Dart**, with a **Serverpod 4** endpoint for deployment
- Rules: pure Dart package `core/` (`syndicate_core`) used by both sides

## Layout

```
core/      syndicate_core: models, extraction, linking, ranking, weaving,
           verification, custody log, synthetic data, orchestrator service, tests
server/    Dart backend: local HTTP API + static hosting (bin/server.dart),
           Serverpod endpoint (serverpod/investigation_endpoint.dart),
           Serverpod deployment steps (SERVERPOD.md)
app/       Case Link: Flutter web app (overview, networks, case file, leads, custody)
```

## Run the demo (local preview)

Requires Flutter 3.44+ (Dart 3.12+). Run from the project root.

```bash
# 1. Backend (and served Flutter web build) on http://127.0.0.1:8080
cd app && flutter pub get && flutter build web --release && cd ..
# If Windows blocks Flutter's font-subset.exe (Application Control policy),
# add --no-tree-shake-icons: it skips that step and keeps the full icon font.
cd server && dart pub get && cd ..
dart run server/bin/server.dart --port 8080
```

Open <http://127.0.0.1:8080>. The server hosts both the API and the web app,
so the browser talks to the real Dart backend on the same origin.

Other options:

```bash
# Core tests (19 tests, offline rules)
cd core && dart pub get && dart test

# Front end dev server (hot reload); it calls the API on 127.0.0.1:8080
cd app && flutter run -d chrome

# API only
dart run server/bin/server.dart --port 8080
```

If the backend is unreachable, the Flutter app falls back to running the same
`syndicate_core` rules inside the browser ("Offline rules" badge).

## Unified app with multimodal evidence (images, audio, video, PDF, AI)

The `multimodal/` folder serves one Case Link web app with all seven tabs:
**Overview, Networks, Case file, Leads, Custody, Evidence and AI Investigator**.
It uses Python 3 (standard library plus optional PyMuPDF, already present here)
and ports the Dart core rules to Python (`multimodal/core_port.py`), so the
original five tabs work without rebuilding the Flutter screen. The compiled
Flutter build stays available at `/classic`.

```bash
# From the project root. Serves the unified Case Link app at /.
python multimodal/server.py --port 8080 --demo
```

Open <http://127.0.0.1:8080/>. The `--demo` flag loads four synthetic files on
first start: a payment receipt PNG, a scam call WAV, a bank statement PDF and a
text follow-up. Old `/evidence.html` links redirect to `/#evidence`.

What the Evidence and AI Investigator tabs add:

- **Evidence intake:** drag and drop images, audio, video, PDFs and text notes,
  or paste a text note. Every file is stored locally and hashed with SHA-256.
- **AI media reading (optional):** with `OPENROUTER_API_KEY`, an OpenRouter model reads images
  (OCR), audio and video (transcription), and PDFs/documents. It returns
  quoted OCR/transcript segments, identifiers, draft claims, risk flags and
  follow-up questions. Without a key, images and audio from the demo bundle
  use bundled synthetic text and PDFs/text use local rules.
- **Validated AI output:** identifiers and citations are checked against the
  source text; unsupported ones are dropped and listed. Evidence text is sent
  as untrusted data with no tools.
- **Cross-modal linking:** extracted phones, UPI IDs, accounts, wallets,
  domains and IPs are linked to the 50 synthetic complaints (NET-A, NET-B,
  NET-C) and to other evidence files. AI-found linked identifiers stay marked
  as leads.
- **Media-aware ranking:** identifiers are scored by evidence type strength,
  cross-file support, known-network match and AI discovery, with a reason for
  each point.
- **AI investigator and case brief:** ask questions across all evidence; each
  answer shows clickable citations that jump to the quoted segment or time.
- **Human gate:** AI draft claims stay `proposed` until a named investigator
  approves or rejects them. The AI has no approve, delete or export tool.
- **Export and custody:** download a JSON case file with manifest hashes,
  analyses, links, ranking, decisions and the hash-chained custody log.

Try the AI features:

```bash
# Windows (Git Bash)
export OPENROUTER_API_KEY=your_key_here
python multimodal/server.py --port 8080 --demo
# or copy multimodal/.env.example to multimodal/.env and fill OPENROUTER_API_KEY
```

Check the new module without a key (includes a mocked AI server):

```bash
python multimodal/test_lab.py
```

The Flutter screen and the Dart core are unchanged by this module. The
unified web app is served by Python because the Flutter SDK was not installed
in the workspace where it was built. The old tabs call the ported core API
(`/api/state`, `/api/link`, `/api/reset`, `/api/decisions`,
`/api/custody/verify`, `/api/export`); the media tabs call
`/api/multimodal/*`.

## API (local server)

| Method | Route | Purpose |
| --- | --- | --- |
| GET | `/api/health` | Health check |
| GET | `/api/state` | Full snapshot (complaints, networks, cases, custody) |
| POST | `/api/link` | Run observe → extract → link → weave → verify → flag → human gate |
| POST | `/api/reset` | Clear results and decisions; keep the evidence manifest |
| POST | `/api/decisions` | `{claimId, status, approver}` approve or reject a claim |
| POST | `/api/custody/verify` | Re-hash evidence files and check the custody log chain |
| GET | `/api/export?network=NET-A&by=Name` | Case file export with citations and file hashes |
| GET | `/api/multimodal/state` | Media evidence snapshot, analyses, links, ranking, brief |
| POST | `/api/multimodal/evidence` | Add image, audio, video, PDF or text evidence |
| POST | `/api/multimodal/demo` | Load the demo media bundle |
| POST | `/api/multimodal/decision` | Approve or reject a media draft claim |
| POST | `/api/multimodal/ask` | Ask the AI Investigator (offline rules or Gemini) |
| POST | `/api/multimodal/brief` | Build or refresh the case brief |
| POST | `/api/multimodal/custody/verify` | Re-hash media files and check media custody |

Serverpod endpoint equivalents are in `server/SERVERPOD.md`.

## Three-minute demo

1. Open **Overview**: 50 separate grey dots, one per complaint. Press
   **Link the cases**.
2. The dots color into 3 networks (18, 14 and 12 complaints) and the
   orchestrator loop shows each step. Open **Networks** → open the
   18-complaint network.
3. In **Account ranking**, hover (or click) an account to explain its score:
   recency, money possibly left, victims and volume. Accounts reached via the
   money trail show `hop 1` and are not named in complaints.
4. Open **Case file** → click a citation to see the source line highlighted and
   the full SHA-256 of the file.
5. Open **Leads**: a dashed weak bridge (C10–C45, shared secondary phone) and a
   script-similarity lead (C46) are flagged, never merged. The false-link
   protection panel on Overview explains ignored helpline, victim-own and
   official-portal mentions.
6. Enter your name in **Case file**, approve one claim, then **Export case
   file** (downloads `NET-A_case_file.json`).
7. Open **Custody** and press **Verify custody**.

## What the rules do

- **Extraction**: phones, UPI IDs, account numbers, domains, wallets (BTC, ETH,
  USDT-TRON), IPv4; reads Hindi (Devanagari) digits. Offline, no language model.
- **False-link protection**: ignores helpline numbers, victims' own numbers and
  official portals (`.gov.in`, `nic.in`), so shared innocent mentions never
  merge cases.
- **Network detection**: an identifier in 3+ complaints merges them. An
  identifier shared by only 2 complaints is a weak bridge; it merges only if
  the same pair shares a second hard identifier, otherwise it stays a dashed
  lead. Script similarity (word overlap ≥ 45%) is always a dashed lead.
- **Account ranking**: rule-based 0–100 score = recency (30) + money possibly
  left (25) + victims (30) + volume (15), with a reason for every point.
  Beneficiary accounts are found by following ledger transfers.
- **Case weaving**: timeline plus claims that each cite file, line and hash.
- **Self-correction**: one draft claim per case cites the wrong ledger line;
  the verifier rejects it and the scripted agent repairs the citation, then it
  passes. Logged in the case file.
- **Custody**: SHA-256 of every evidence file plus an append-only hash-chained
  log (dataset load, link, approvals, custody check, export). Tampering with a
  file or a log entry fails the check (covered by tests).
- **Human gate**: claims stay `proposed` until a named investigator approves
  or rejects them. The agent has no approve or export tool.

## Limits and safeguards

- **Synthetic data is clean**: the 3-network result shows the pipeline works,
  not its accuracy on real complaints.
- **Added in this build**: Tesseract OCR for images (offline), a live
  tool-calling investigation agent (`/api/multimodal/agent`), optional login
  with roles (`/api/auth/login`, default admin/admin), and at-rest encryption
  of evidence files (Fernet, key in `multimodal/data/.secret.key`).
- **Still not in this build**: SSO/external identity providers, database-backed
  user store, and production-grade key management. The agent is read-only: it
  cannot approve, delete, send or export. The deterministic rules run offline.
- **Evidence law**: the export lists file hashes to help prepare a certificate.
  It is not one. Under section 63(4) of the Bharatiya Sakshya Adhiniyam, the
  certificate includes a hash and an expert's certification.
- **Fairness**: a shared identifier is a lead, not proof of guilt. Mule account
  holders may themselves be victims.
- Run it locally and never load real victim data.
- **Serverpod status**: the endpoint file targets the Serverpod 4.2 API but
  was not compiled with the Serverpod CLI in this workspace. See
  `server/SERVERPOD.md`.
