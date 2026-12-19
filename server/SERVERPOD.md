# Serverpod deployment notes

The backend rules live in `core/` as the pure Dart package `syndicate_core`.
`server/serverpod/investigation_endpoint.dart` wraps that package as a
**Serverpod 4** endpoint (`InvestigationEndpoint extends Endpoint`). It was
written against the Serverpod 4.2 API (`Endpoint`, `Session`, typed `Future`
methods) and returns JSON strings so the Flutter app can decode the same
snapshot shape that the local HTTP server returns.

> Honest status: in this workspace the Serverpod CLI and Serverpod runtime were
> not installed, so the endpoint file was **not compiled or started with
> Serverpod**. The local preview runs `server/bin/server.dart`, which calls the
> same `InvestigationService` methods. Run `serverpod generate` on your
> Serverpod project once and fix any generated-type mismatch before deploying.

## 1. Create a Serverpod project

```bash
dart install serverpod_cli
serverpod create syndicate_stack
```

Choose the default project type (server + Flutter app). Serverpod 4 runs an
embedded Postgres in development, so no Docker setup is needed.

## 2. Add the core package to the server

Edit `syndicate_stack/syndicate_stack_server/pubspec.yaml`:

```yaml
dependencies:
  serverpod: 4.2.0
  syndicate_core:
    path: ../../core   # adjust to where this workspace's core/ folder is
```

Copy the endpoint file:

```
cp server/serverpod/investigation_endpoint.dart \
   syndicate_stack/syndicate_stack_server/lib/src/endpoints/
```

You can delete the scaffolded sample endpoint or leave it. The endpoint has no
database tables; it keeps one in-memory `InvestigationService` for the running
server process, exactly like the local server. (State resets when the server
restarts. If you need persistence, store the exported case files or claim
decisions in a Serverpod model/table.)

## 3. Generate the client and start

```bash
cd syndicate_stack/syndicate_stack_server
serverpod generate
cd ..
serverpod start
```

Serverpod generates `client.investigation`:

```dart
final snapshot = jsonDecode(await client.investigation.state()) as Map<String, dynamic>;
final linked   = jsonDecode(await client.investigation.link()) as Map<String, dynamic>;
final decided  = jsonDecode(await client.investigation.decideClaim(claimId, 'approved', 'Inspector Rao'));
final checked  = jsonDecode(await client.investigation.verifyCustody());
final exported = jsonDecode(await client.investigation.exportCase('NET-A', exportedBy: 'Inspector Rao'));
final reset    = jsonDecode(await client.investigation.reset());
```

## 4. Point the Flutter app at Serverpod

Two options:

1. **Keep the REST client.** The Flutter app (`app/lib/api.dart`) calls
   `/api/*` over HTTP. Expose the same routes on Serverpod's web server, or
   serve `app/build/web` next to your Serverpod deployment and add a small
   route layer that calls `InvestigationService`.
2. **Use the generated client.** In `app/lib/api.dart`, replace the `_http`
   calls with the generated `client.investigation.*` calls above. Every method
   returns the same JSON map, so the rest of the app does not change.

Set the server URL for the web build with
`--dart-define=API_BASE=https://your-serverpod-host/` or Serverpod's
`SERVER_URL` define when you switch to the generated client.

## Endpoint methods

| Serverpod method | Local REST route | Purpose |
| --- | --- | --- |
| `investigation.state()` | `GET /api/state` | Full snapshot (idle or linked) |
| `investigation.link()` | `POST /api/link` | Run observe → extract → link → weave → verify → flag → human gate |
| `investigation.reset()` | `POST /api/reset` | Clear results, keep the evidence manifest |
| `investigation.decideClaim(claimId, status, approver)` | `POST /api/decisions` | Approve or reject one claim under a named investigator |
| `investigation.verifyCustody()` | `POST /api/custody/verify` | Re-hash evidence and walk the custody log chain |
| `investigation.exportCase(networkId, {exportedBy})` | `GET /api/export?network=NET-A&by=Name` | Reviewable case file export with hashes |

## Before any real use

The endpoint has **no login, no roles and no encryption**, and it uses synthetic
data. Add Serverpod authentication (`requireLogin => true`) and a real
evidence store before any pilot, and never load real victim data into this
local build.
