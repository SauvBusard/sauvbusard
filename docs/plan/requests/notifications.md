# Notifications : contrat et plan (décisions du lead)

Amendements du lead, prioritaires sur le texte du plan ci-dessous :

- Pas d'étape 0 séparée : l'agent S applique lui-même la section 2 dans `docs/api/openapi.yaml` et `docs/domain/reference.md` (il possède ces deux fichiers pour cette tâche). W possède le reste de `docs/**`.
- Le changement de version de la politique de confidentialité (`2026-12-25`) est confirmé.
- Chaque agent committe sur sa propre branche (`feat/notifications-server`, `-app`, `-web`), partie de `feat/notifications`, sans ligne d'attribution, et ne pousse pas. Le lead fusionne.
- Toute divergence nécessaire par rapport au contrat : l'ajouter en fin de ce fichier sous « Écarts » dans sa branche et la signaler dans le rapport final.

# Plan: member push notifications, preferences, admin messages, diagnostics

Explored read-only. The plan is split into four parts: step 0 (contract commit by the lead), then S (server), A (app) and W (web+docs) running in parallel.

## 0. Why admins get nothing today (from reading the code)

- **R1 Nobody finds the setting.** Push is off by default (`push.enabled.<user>` is missing). The only switch sits under Paramètres › Administration (`settings_screen.dart:184`), and nothing ever invites the admin to turn it on.
- **R2 Failures are invisible.** They are only logged at `warn` (`push/mod.rs`, `apns.rs`, `fcm.rs`). A missing env var shows up only as a `push disabled` line at startup. Two likely real causes cannot be seen anywhere:
  - FCM project mismatch: `google-services.json` and `FCM_SERVICE_ACCOUNT_JSON` from different projects gives 403 `SENDER_ID_MISMATCH`.
  - APNs refusals.
- **R3 Devices are deleted on the server while the app still says "Activées".** Causes: APNs `DeviceTokenNotForTopic` (for example a re-signed or sideloaded build), FCM `UNREGISTERED`, and `revoke_all_families` (`auth/accounts.rs:190`). The app re-registers only on a cold start (`_syncUser`).
- **R4 Changing the role deletes devices** (`routes/admin.rs:437`). A re-promoted admin silently has no device.
- **R5 Android foreground notifications share one id.** `NOTIFICATION_ID = 1` and the `PendingIntent` request code `0` mean each new notification replaces the previous one, and an older notification opens the newest route. Harmless for registrations, wrong for messages.

Fixes below: invitation card (R1), `GET /admin/push/status` and the test button (R2), re-registration on resume plus handling a `gone` result from the test (R3), stop deleting on role change (R4), one id per type on Android (R5).

## 1. Coalescing check (decision 6)

The current code claims the 60 s per-device slot *before* sending. Problems:
- A failed send (5xx, 429, network) still holds the slot for 60 s.
- Inside the window, later alerts are dropped. Because `collapse-id`/`tag` is `registrations`, the visible notification just keeps the earlier N, and the app's Validations screen shows the live count anyway. So the only loss is a stale N during a burst. That is acceptable.

Fix, without a deferred send and without `sleep`:
- (a) Release the claim when the result is `Failed` or `Gone`.
- (b) Filter by the `registrations` preference *before* claiming.
- (c) Admin messages and tests never go through `claim`.

New test: `a_failed_registration_alert_does_not_hold_the_sixty_second_window`.

## 2. Contract (step 0: the lead commits this into `docs/api/openapi.yaml` and `docs/domain/reference.md` before branching)

Step 0 is mandatory: `server/tests/members_only.rs::route_discovery_covers_the_whole_contract` fails if a route is missing from openapi `paths`.

### 2.1 Choices already made (do not reopen)

**Preferences endpoint.** Dedicated `GET`/`PATCH /me/notification-preferences` rather than a field in `GET /me`:
- `GET /me` runs under `GraceUser`, is large and refreshes `last_seen_at`.
- PATCH lets one switch be changed without resending the others.
- The app fetches preferences only when the Notifications section is visible.

**Idempotency.** The API has no `Idempotency-Key` header; existing routes are idempotent on a client `id` (UUID), for example `POST /reports`. `POST /admin/notifications` follows the same rule: a repeated `id` returns 200 with the stored row.

**Audit trail.** Admin messages are not written to `admin_events`: its `action` CHECK would need a table rebuild. The `admin_notifications` table itself is the trail (author, time, audience, counts).

**Invitation state is local** (kv), because the master switch is per phone.

**Payload route strings** are abstract and mapped by the app:
- `/admin/accounts?status=pending` (unchanged, so old app versions keep working)
- `/messages/<uuid>`
- `/settings`

The FCM data key is `notification_id`, not `message_id`, to stay clear of FCM reserved keys.

### 2.2 Roles

| Route | Who | Refusals |
|---|---|---|
| `GET`/`POST /me/push-devices`, `DELETE /me/push-devices/{id}`, `POST /me/push-devices/test`, `GET`/`PATCH /me/notification-preferences`, `GET /me/notifications`, `GET /me/notifications/{id}` | every `active` account of any grade, without a 2FA session | 401 `unauthorized`, 403 `account_pending` / `account_suspended` / `account_rejected` / `account_deletion_pending` (existing extractor), 403 `personal_token_not_allowed` |
| `GET`/`POST /admin/notifications`, `POST /admin/notifications/preview`, `GET /admin/push/status` | admin in a 2FA session (`require_admin_session`) | 403 `forbidden`, 403 `mfa_enrolment_required` |

### 2.3 openapi paths (verbatim-ready, insert under `paths:`)

```yaml
  /me/push-devices:
    get:
      tags: [me]
      operationId: listPushDevices
      description: The caller's push devices, newest first, never the token. Every active account.
      responses:
        '200': { description: Devices, content: { application/json: { schema: { type: array, items: { $ref: '#/components/schemas/PushDevice' } } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }
    post:
      tags: [me]
      operationId: registerPushDevice
      description: |
        Registers the caller's phone for push notifications (owner decision 2026-12-25: every active member, any grade, no 2FA session).
        `apns`: 64 to 200 hexadecimal characters (stored lowercase). `fcm`: 100 to 4096 characters among `A-Z a-z 0-9 _ : -`. Otherwise 422 `validation`, field `token`.
        Upsert on (`platform`, `token`): own token again 200 same device (`app_version`, `last_used_at` refreshed); a token held by another account moves to the caller (201, new id; `push_device_removed` on the former holder).
        At most 10 devices per account: 409 `device_limit_reached`. Security event `push_device_registered` (target `push_device`).
        Devices are deleted with every session (password change or recovery, admin 2FA reset, suspension, rejection, deletion request), when the account is erased, and when the push service answers that the token is gone
        (APNs 410 or 400 `BadDeviceToken` / `DeviceTokenNotForTopic`; FCM 404 `UNREGISTERED` or 400 `INVALID_ARGUMENT` on `message.token`). A grade change keeps them.
        What is sent: webhooks `pushApns` and `pushFcm`; recipients filtered by /me/notification-preferences.
      requestBody: { required: true, content: { application/json: { schema: { $ref: '#/components/schemas/PushDeviceInput' } } } }
      responses:
        '200': { description: Already registered by the caller; refreshed, content: { application/json: { schema: { $ref: '#/components/schemas/PushDevice' } } } }
        '201': { description: Registered, content: { application/json: { schema: { $ref: '#/components/schemas/PushDevice' } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }
        '409': { $ref: '#/components/responses/Conflict' }
        '422': { $ref: '#/components/responses/Invalid' }

  /me/push-devices/test:
    post:
      tags: [me]
      operationId: testPushDevices
      description: |
        Sends the test notification (type `test`) synchronously to every device of the caller, ignoring preferences and the 60 s registration window, and returns one result per device.
        A `gone` device is deleted. No device: 409 `no_push_device`. At most one call per account per 30 s: 429 `rate_limited` with `Retry-After`.
      responses:
        '200': { description: Per-device outcome, content: { application/json: { schema: { $ref: '#/components/schemas/PushTestResult' } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }
        '409': { $ref: '#/components/responses/Conflict' }
        '429': { $ref: '#/components/responses/TooMany' }

  /me/notification-preferences:
    get:
      tags: [me]
      operationId: getNotificationPreferences
      description: Account-wide notification kinds the caller is eligible for, each `true` unless turned off. `registrations` is present for admins only; `messages` for everyone.
      responses:
        '200': { description: Preferences, content: { application/json: { schema: { $ref: '#/components/schemas/NotificationPreferences' } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }
    patch:
      tags: [me]
      operationId: patchNotificationPreferences
      description: |
        Changes some kinds; returns all of them. Unknown key, non-boolean value, empty body, or `registrations` from a non-admin: 422 `validation` (field = key).
        A stored `registrations` choice survives a grade change but is ignored and not returned while the account is not admin.
      requestBody: { required: true, content: { application/json: { schema: { $ref: '#/components/schemas/NotificationPreferencesPatch' } } } }
      responses:
        '200': { description: Preferences, content: { application/json: { schema: { $ref: '#/components/schemas/NotificationPreferences' } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }
        '422': { $ref: '#/components/responses/Invalid' }

  /me/notifications:
    get:
      tags: [me]
      operationId: listMyNotifications
      description: Administrator messages addressed to the caller (audience at send time) in the last 90 days, newest first, whatever the caller's preferences. No author.
      parameters:
        - name: limit
          in: query
          schema: { type: integer, minimum: 1, maximum: 100, default: 50 }
      responses:
        '200': { description: Messages, content: { application/json: { schema: { $ref: '#/components/schemas/MemberNotificationList' } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }

  /me/notifications/{id}:
    get:
      tags: [me]
      operationId: getMyNotification
      description: One message of /me/notifications. 404 if not addressed to the caller or older than 90 days.
      parameters: [ { $ref: '#/components/parameters/Id' } ]
      responses:
        '200': { description: Message, content: { application/json: { schema: { $ref: '#/components/schemas/MemberNotification' } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }
        '404': { $ref: '#/components/responses/NotFound' }

  /admin/notifications:
    get:
      tags: [admin]
      operationId: adminListNotifications
      description: Messages sent by administrators (kept 90 days), newest first. Admin with a 2FA session.
      parameters:
        - $ref: '#/components/parameters/Limit'
        - $ref: '#/components/parameters/Cursor'
      responses:
        '200': { description: Page, content: { application/json: { schema: { $ref: '#/components/schemas/AdminNotificationPage' } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }
        '422': { $ref: '#/components/responses/Invalid' }
    post:
      tags: [admin]
      operationId: adminSendNotification
      description: |
        Stores and sends a message to the active accounts of the audience (status `active`, no deletion pending), resolved now and stored as recipients.
        Sending is asynchronous after the response (status `sending`, then `sent`; `interrupted` if the server stopped before the end); the push goes to every device of recipients whose `messages` preference is on (webhooks `pushApns`, `pushFcm`) and the counts are updated as devices answer.
        Idempotent on `id`: an existing id returns 200 with the stored message, before any other check.
        Same title, text and audience as a non-interrupted message of the last 24 h: 409 `notification_duplicate`. Less than 60 s after the author's previous message: 429 `rate_limited` (`Retry-After`).
        Validation (422 `validation`): `id` UUID; `title` 1 to 60 characters after trimming, no control character; `body` 1 to 300 characters after trimming, line feeds allowed, no other control character;
        `audience` `all` (with `grades` absent or empty) or `grades` (1 to 4 distinct grade codes). Must not contain personal data or nest locations (clients say so).
      requestBody: { required: true, content: { application/json: { schema: { $ref: '#/components/schemas/AdminNotificationInput' } } } }
      responses:
        '200': { description: Already sent with this id, content: { application/json: { schema: { $ref: '#/components/schemas/AdminNotification' } } } }
        '202': { description: Stored, sending, content: { application/json: { schema: { $ref: '#/components/schemas/AdminNotification' } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }
        '409': { $ref: '#/components/responses/Conflict' }
        '422': { $ref: '#/components/responses/Invalid' }
        '429': { $ref: '#/components/responses/TooMany' }

  /admin/notifications/preview:
    post:
      tags: [admin]
      operationId: adminPreviewNotification
      description: Counts for the confirmation step, nothing stored or sent. Same audience rules as POST /admin/notifications (422 `validation`).
      requestBody: { required: true, content: { application/json: { schema: { $ref: '#/components/schemas/AdminNotificationAudience' } } } }
      responses:
        '200': { description: Counts, content: { application/json: { schema: { $ref: '#/components/schemas/AdminNotificationPreview' } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }
        '422': { $ref: '#/components/responses/Invalid' }

  /admin/push/status:
    get:
      tags: [admin]
      operationId: adminPushStatus
      description: Read-only push diagnostics. Last outcomes are kept in memory since the server start (`since`). Never a token.
      responses:
        '200': { description: Status, content: { application/json: { schema: { $ref: '#/components/schemas/PushStatus' } } } }
        '401': { $ref: '#/components/responses/Unauthorized' }
        '403': { $ref: '#/components/responses/Forbidden' }
```

### 2.4 Component schemas

`PushDevice` and `PushDeviceInput` are unchanged. Add:

```yaml
    PushOutcome: { type: string, enum: [delivered, gone, failed, disabled], description: 'disabled = the service of this platform is not configured on the server' }
    PushTestResult:
      type: object
      required: [results]
      properties:
        results:
          type: array
          items:
            type: object
            required: [device_id, platform, outcome, reason]
            properties:
              device_id: { type: string, format: uuid }
              platform: { type: string, enum: [apns, fcm] }
              outcome: { $ref: '#/components/schemas/PushOutcome' }
              reason: { type: [string, 'null'], description: 'APNs `reason`, FCM `errorCode` or else `error.status`, `unreachable`, `token_refused`, `service_disabled`; null when delivered' }
    NotificationPreferences:
      type: object
      required: [messages]
      additionalProperties: false
      properties:
        registrations: { type: boolean, description: Admins only }
        messages: { type: boolean }
    NotificationPreferencesPatch:
      type: object
      minProperties: 1
      additionalProperties: false
      properties:
        registrations: { type: boolean }
        messages: { type: boolean }
    Grade: { type: string, enum: [observer, confirmed_observer, data_manager, admin] }
    AdminNotificationAudience:
      type: object
      required: [audience]
      properties:
        audience: { type: string, enum: [all, grades] }
        grades: { type: array, items: { $ref: '#/components/schemas/Grade' }, maxItems: 4, uniqueItems: true }
    AdminNotificationInput:
      allOf:
        - $ref: '#/components/schemas/AdminNotificationAudience'
        - type: object
          required: [id, title, body]
          properties:
            id: { type: string, format: uuid }
            title: { type: string, minLength: 1, maxLength: 60 }
            body: { type: string, minLength: 1, maxLength: 300 }
    AdminNotificationPreview:
      type: object
      required: [targeted_accounts, devices_targeted]
      properties:
        targeted_accounts: { type: integer, minimum: 0 }
        devices_targeted: { type: integer, minimum: 0, description: Devices of targeted accounts whose messages preference is on }
    AdminNotification:
      type: object
      required: [id, title, body, audience, grades, author_id, author_pseudonym, created_at, status, targeted_accounts, devices_targeted, devices_delivered, devices_failed, completed_at]
      properties:
        id: { type: string, format: uuid }
        title: { type: string }
        body: { type: string }
        audience: { type: string, enum: [all, grades] }
        grades: { type: array, items: { $ref: '#/components/schemas/Grade' }, description: Empty for all }
        author_id: { type: [string, 'null'], format: uuid, description: Null once the author account is erased }
        author_pseudonym: { type: [string, 'null'] }
        created_at: { type: string, format: date-time }
        status: { type: string, enum: [sending, sent, interrupted] }
        targeted_accounts: { type: integer }
        devices_targeted: { type: integer, description: Set when sending starts }
        devices_delivered: { type: integer }
        devices_failed: { type: integer, description: 'failed, gone or service not configured' }
        completed_at: { type: [string, 'null'], format: date-time }
    AdminNotificationPage:
      type: object
      required: [items, next_cursor]
      properties:
        items: { type: array, items: { $ref: '#/components/schemas/AdminNotification' } }
        next_cursor: { type: [string, 'null'] }
    MemberNotification:
      type: object
      required: [id, title, body, created_at]
      properties:
        id: { type: string, format: uuid }
        title: { type: string }
        body: { type: string }
        created_at: { type: string, format: date-time }
    MemberNotificationList:
      type: object
      required: [items]
      properties:
        items: { type: array, items: { $ref: '#/components/schemas/MemberNotification' } }
    PushDelivery:
      type: object
      required: [at, kind, outcome, http_status, reason]
      properties:
        at: { type: string, format: date-time }
        kind: { type: string, enum: [registration_pending, admin_message, test] }
        outcome: { type: string, enum: [delivered, gone, failed] }
        http_status: { type: [integer, 'null'] }
        reason: { type: [string, 'null'] }
    PushServiceStatus:
      type: object
      required: [configured, disabled_reason, devices, last, last_failure]
      properties:
        configured: { type: boolean }
        disabled_reason: { type: [string, 'null'], description: Server configuration message when not configured }
        devices: { type: integer }
        last: { oneOf: [ { $ref: '#/components/schemas/PushDelivery' }, { type: 'null' } ] }
        last_failure: { oneOf: [ { $ref: '#/components/schemas/PushDelivery' }, { type: 'null' } ] }
    PushStatus:
      type: object
      required: [since, accounts_with_devices, apns, fcm]
      properties:
        since: { type: string, format: date-time }
        accounts_with_devices: { type: integer }
        apns:
          allOf:
            - $ref: '#/components/schemas/PushServiceStatus'
            - type: object
              required: [environment, topic]
              properties:
                environment: { type: string, enum: [production, sandbox] }
                topic: { type: string }
        fcm:
          allOf:
            - $ref: '#/components/schemas/PushServiceStatus'
            - type: object
              required: [project_id]
              properties:
                project_id: { type: [string, 'null'] }
```

### 2.5 Webhooks

Replace `registrationPendingApns`/`registrationPendingFcm` with `pushApns` and `pushFcm`, each `oneOf` three bodies. Keep the existing RegistrationPending schemas and add `AdminMessageApns`, `PushTestApns`, `AdminMessageFcm`, `PushTestFcm`.

**APNs headers:**
- Always: `apns-push-type: alert`, `apns-priority: 10`.
- `apns-collapse-id`: `registrations` | `<notification id>` | `test`.

**APNs bodies:**
- registration: unchanged.
- message: `{"aps":{"alert":{"title":"<title>","body":"<body>"},"sound":"default","thread-id":"messages"},"type":"admin_message","route":"/messages/<id>","notification_id":"<id>"}`
- test: `{"aps":{"alert":{"title":"SauvBusard","body":"Notification de test : ce téléphone reçoit bien les notifications SauvBusard."},"sound":"default","thread-id":"test"},"type":"test","route":"/settings"}`

**FCM bodies:**
- registration: unchanged.
- message: `{"message":{"token":"…","notification":{"title":"<title>","body":"<body>"},"data":{"type":"admin_message","route":"/messages/<id>","notification_id":"<id>"},"android":{"priority":"high","collapse_key":"<id>","notification":{"tag":"message-<id>","channel_id":"admin_messages"}}}}`
- test: `{"message":{"token":"…","notification":{"title":"SauvBusard","body":"<test body>"},"data":{"type":"test","route":"/settings"},"android":{"priority":"high","collapse_key":"test","notification":{"tag":"test","channel_id":"admin_messages"}}}}`

### 2.6 New error codes (reference.md « Codes d'erreur des comptes », with client texts)

| Code | HTTP | Case | Client text |
|---|---|---|---|
| `no_push_device` | 409 | test without a registered device | « Aucun appareil n'est enregistré. Activez les notifications sur ce téléphone. » |
| `notification_duplicate` | 409 | same message within 24 h | « Ce message a déjà été envoyé dans les dernières 24 heures. » |

Existing codes reused: `rate_limited` (429), `validation`, `device_limit_reached` (its text becomes "per account").

### 2.7 reference.md

Rename « Notifications push des administrateurs » to **« Notifications push »**. Rules table:
- Qui: tout compte actif, depuis l'app (interrupteur « Sur ce téléphone »).
- Types:
  - `registration_pending`: admins, préférence `registrations`, défaut activé.
  - `admin_message`: tous, préférence `messages`, défaut activé.
  - `test`: le membre lui-même.
- Préférences par compte (tous ses appareils), absentes = activées.
- Contenus: the exact texts from 2.5.
- Toucher:
  - inscription → « Validations » (admin seulement)
  - message → écran du message
  - test → Paramètres
  - autre route ignorée
- Fréquence: inscriptions au plus 1 par appareil et par 60 s (un échec ne compte pas) ; messages et test jamais regroupés.
- Effacement: the list from 2.3 (grade change no longer deletes).
- Journal: unchanged.

New subsection **« Messages des administrateurs »**:
- Titre ≤ 60, texte ≤ 300.
- Public: tout le monde, ou un ou plusieurs grades (Observateur, Observateur confirmé, Manageur de données, Administrateur).
- Aperçu avec le nombre de comptes et d'appareils, puis confirmation.
- Envoi asynchrone, compteurs dans l'historique.
- Doublon 24 h, 1 par auteur et par minute.
- Conservation 90 jours (purge quotidienne).
- Membres: relecture 90 jours.
- Interdit: donnée personnelle, position ou code de nid (rappel affiché sous le texte).

Diagnostics: `GET /admin/push/status`, `POST /me/push-devices/test`.

## 3. Migration `server/migrations/0028_notifications.sql`

```sql
CREATE TABLE notification_preferences (
    account_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (length(kind) BETWEEN 1 AND 32),
    enabled INTEGER NOT NULL CHECK (enabled IN (0, 1)),
    updated_at TEXT NOT NULL,
    PRIMARY KEY (account_id, kind)
) WITHOUT ROWID;

CREATE TABLE admin_notifications (
    id TEXT PRIMARY KEY,
    author_id TEXT REFERENCES users(id) ON DELETE SET NULL,
    title TEXT NOT NULL CHECK (length(title) BETWEEN 1 AND 60),
    body TEXT NOT NULL CHECK (length(body) BETWEEN 1 AND 300),
    audience TEXT NOT NULL CHECK (audience IN ('all', 'grades')),
    grades TEXT NOT NULL DEFAULT '[]' CHECK (json_valid(grades)),
    status TEXT NOT NULL DEFAULT 'sending' CHECK (status IN ('sending', 'sent', 'interrupted')),
    targeted_accounts INTEGER NOT NULL DEFAULT 0,
    devices_targeted INTEGER NOT NULL DEFAULT 0,
    devices_delivered INTEGER NOT NULL DEFAULT 0,
    devices_failed INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    completed_at TEXT
);
CREATE INDEX admin_notifications_created ON admin_notifications (created_at, id);
CREATE INDEX admin_notifications_author ON admin_notifications (author_id, created_at);

CREATE TABLE admin_notification_recipients (
    notification_id TEXT NOT NULL REFERENCES admin_notifications(id) ON DELETE CASCADE,
    account_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    PRIMARY KEY (notification_id, account_id)
) WITHOUT ROWID;
CREATE INDEX admin_notification_recipients_account ON admin_notification_recipients (account_id, notification_id);
```

Notes:
- `kind` has no enum CHECK on purpose: a new kind is a code constant, with no table rebuild. Allowed kinds live in `push::KINDS`.
- No change to `users`, `account_events` or `admin_events`.
- `foreign_keys(true)` is already set in `db.rs`, so recipients cascade.

## 4. Tasks

**Shared rules for all three agents:**
- No comments.
- Runtime `sqlx::query` only, like the existing code (no new `.sqlx` entries).
- No new dependencies.
- Contract changes go through `docs/plan/requests/notifications.md` (owned by W, append-only for the others).

### S — server

**Owns:** `server/**`.

1. **`push/mod.rs`**
   - `enum Kind { RegistrationPending, AdminMessage{id,title,body}, Test }` and payload builders `apns_payload(&Kind)` / `fcm::message(token,&Kind)` per 2.5.
   - `apns.send(token, payload, collapse_id)`.
   - Outcomes carry `http_status: Option<u16>` and `reason: Option<String>`. FCM reason: `details[].errorCode`, else `error.status`. Network failure: `unreachable`. OAuth refused or unreachable: `token_refused`.
   - In-memory `last` and `last_failure` per service.
   - `claim` released on Failed or Gone.
   - Registration query filtered by `notification_preferences` (`kind='registrations' AND enabled=0` excluded) before claiming.
   - `spawn_admin_message(pool,id)`: sets `devices_targeted`, then updates counts after each device; at the end `status='sent'`, `completed_at`.
   - `send_test(pool, account) -> Vec<result>`.
   - `mark_interrupted(pool)` called from `cli.rs` serve (`UPDATE … SET status='interrupted' WHERE status='sending'`).
   - Test rate limit: in-memory map, 30 s.
   - `pub const KINDS`.
2. **`routes/push_devices.rs`**
   - Drop `require_admin`.
   - Add `test`.
3. **New `routes/notifications.rs`**
   - Preferences GET/PATCH.
   - `/me/notifications` and `/me/notifications/{id}`.
   - `/admin/notifications` GET (`pair_cursor` on `(created_at,id)`, `limit(&p,50,200)`, `page()`), POST (checks in the order given in 2.3), preview.
   - `/admin/push/status`.
   - Wired in `routes/mod.rs`.
4. **`routes/admin.rs`:** remove `push::remove_all` on role change.
5. **`retention/mod.rs`:** `DELETE FROM admin_notifications WHERE created_at < now-90d`; `Report.admin_notifications`.
6. **`routes/me.rs` export:** add `notification_preferences` (`{kind: bool}`), `push_devices` (PushDevice shape, no token), `admin_notifications_authored` (`id`, `title`, `body`, `audience`, `grades`, `created_at`).
7. **Privacy version:** `config.rs` `PRIVACY_POLICY_VERSION` default `2026-12-25`, plus `tests/auth.rs` and `tests/accounts_flow.rs` literals (see risk 1).
8. **Tests** (exact names; W puts them in parcours)
   - `tests/push_devices.rs` (P59):
     - rename `only_active_admins_may_register_devices` → `every_active_member_may_register_devices`
     - rename `devices_die_with_role_loss_suspension_password_change_and_deletion_request` → `devices_die_with_suspension_password_change_and_deletion_request_but_survive_a_grade_change`
     - add `registration_alerts_skip_admins_who_turned_them_off`
     - add `a_failed_registration_alert_does_not_hold_the_sixty_second_window`
     - add `push_test_reports_each_device_outcome`
     - add `push_test_needs_a_device_and_is_rate_limited`
     - add `push_status_reports_configuration_devices_and_last_outcomes`
     - add `payloads_carry_type_route_thread_and_channel`
   - New `tests/notifications.rs` (P85):
     - `preferences_default_on_and_follow_the_grade`
     - `preferences_patch_validates_kinds`
     - `admin_message_targets_grades_and_respects_preferences`
     - `admin_message_is_idempotent_on_id`
     - `admin_message_duplicates_and_bursts_are_refused`
     - `admin_message_validation`
     - `admin_message_history_paginates_with_counts`
     - `members_read_their_messages_for_ninety_days`
     - `notification_routes_roles`
     - `messages_are_purged_after_ninety_days`
     - `interrupted_sends_are_marked_at_startup`
     - `migration_0028_applies_on_a_populated_base`
     - `export_includes_preferences_devices_and_authored_messages`
   - Reuse the fake APNs/FCM/OAuth server and `APNS_BASE_URL` / `FCM_BASE_URL` / `FCM_TOKEN_URL` from `push_devices.rs` (move shared helpers to `tests/common/`).
   - Use `push.flush()` and the injected clock, no sleep.

**Done when:** `members_only` route discovery passes, and P59.9 bodies are byte-identical for registrations.

**Verify:**
```
cd server && CARGO_BUILD_JOBS=2 cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test && cargo deny check
```

### A — app

**Owns:** `app/lib/**`, `app/test/**`, `app/integration_test/**`, `app/android/app/src/main/**` (Kotlin, `res/values/strings.xml`). No iOS change, so no iOS dry run needed.

1. **`core/push/push_controller.dart`**
   - `pushEligible` = active and no deletion pending, any grade.
   - Remove `PushStatus.forbidden` and its string.
   - `appPathForPushRoute(route, Me)`:
     - `/admin/accounts?status=pending` → `/admin/validations` if admin
     - `/messages/<uuid>` → `/settings/messages/<uuid>`
     - `/settings` → `/settings`
     - anything else → null
   - On resume with status `active`: re-POST the stored token if `push.registered_at.<user>` is older than 12 h. Write that key on each successful POST.
   - Test result `gone` for this device (device id in `push.device.<user>`): forget the device, status `failed`, show Retry.
   - Invitation flag `push.invite.<user>=dismissed`.
2. **New `lib/features/notifications/`**
   - `notifications_repository.dart` (prefs GET/PATCH, test, `/me/notifications`, admin list/preview/send with client UUID v7 kept across retries).
   - `notifications_section.dart` (replaces `PushSettingsRow`; delete `push_settings_row.dart`).
   - `messages_screen.dart`, `message_screen.dart`.
   - `admin_messages_screen.dart` (history and compose; compose → preview sheet → confirm).
   - `notifications_keys.dart`.
3. **Settings:** new group « Notifications » for every eligible user, placed before Administration:
   - master switch (existing keys and states)
   - when enabled: one switch per kind
   - test button when status is active
   - « Messages reçus » row
4. **Routes:**
   - `settings_routes.dart`: `/settings/messages`, `/settings/messages/:id`
   - `admin_routes.dart`: `/admin/messages`, `/admin/messages/new`
   - `admin_home_screen.dart`: row « Messages aux membres »
5. **`app/shell.dart`:** add `pushInviteNoticeFor(ref, context)` last in `notices`. Shown only on the map when all hold: eligible, platform available, `push.enabled.<user>` absent, invite not dismissed. « Activer » → `enable()`; « Non merci » → dismissed for good. Setting the switch either way also hides it.
6. **Android**
   - `PushNotifications.kt`: two channels, `admin_registrations` « Demandes d'inscription » and `admin_messages` « Messages des administrateurs » (description « Messages de l'association et notifications de test »).
   - `show(context,title,body,route,type,notificationId)`: id 1 for registration, `notificationId.hashCode()` for messages, 3 for test; `PendingIntent` request code = same id; channel chosen by type.
   - `SauvBusardMessagingService` passes `data["type"]` and `data["notification_id"]`.
   - `strings.xml`: add `push_channel_messages_name` and `push_channel_messages_description`.
7. **i18n**
   - `settings_fr`: new keys under `notifications.*`; master switch title « Sur ce téléphone ».
   - New `notifications_fr.i18n.json`.
   - `admin_fr` additions.
   - `privacy_fr`: new section « Notifications » (jeton du téléphone pour qui les active, messages des administrateurs conservés 90 jours avec leur auteur, Apple/Google acheminent).
8. **QA keys** (QaId on every interactive widget)
   - Keep: `settings.push`, `settings.push.toggle`, `settings.push.status`, `settings.push.retry`, `settings.push.open_settings`.
   - Add (settings): `settings.notifications`, `settings.notifications.kind.registrations`, `settings.notifications.kind.messages`, `settings.notifications.kinds.error`, `settings.notifications.test`, `settings.notifications.test.result`, `settings.notifications.messages`.
   - Add (invite): `shell.push_invite`, `shell.push_invite.enable`, `shell.push_invite.dismiss`.
   - Add (member messages): `messages.screen`, `messages.empty`, `messages.row.<id>`, `message.screen`, `message.title`, `message.body`.
   - Add (admin): `admin.messages`, `admin.messages.screen`, `admin.messages.new`, `admin.messages.empty`, `admin.messages.more`, `admin.messages.row.<id>`, `admin.messages.row.<id>.counts`, `admin.messages.form.title`, `admin.messages.form.body`, `admin.messages.form.audience.all`, `admin.messages.form.audience.<grade>`, `admin.messages.form.hint`, `admin.messages.form.preview`, `admin.messages.preview.sheet`, `admin.messages.preview.counts`, `admin.messages.preview.send`, `admin.messages.preview.cancel`, `admin.messages.error`.
9. **Tests**
   - `test/core/push/push_controller_test.dart`: eligibility, routes, resume, gone.
   - `test/features/notifications/*_test.dart`.
   - Update `test/features/settings/*`, `test/features/admin/*`, goldens.
   - Integration: rewrite `integration_test/p60_push_test.dart` (P60.01–P60.12), new `integration_test/p84_admin_messages_test.dart`, registered in `all_test.dart`, using `FakePushPlatform`.

**Verify:**
```
cd app && ./tool/gen.sh && flutter analyze && flutter test && flutter build web
qa/run.sh --only app --scenario P60
qa/run.sh --only app --scenario P84
```
The two `qa/run.sh` lines need S merged.

### W — web + docs

**Owns:** `web/**`, `docs/**` (after step 0), `site/**`, `store/**`, `docker-compose.yml` (no change expected), `qa/**` if a seed is needed.

1. **`web/src/features/admin/MessagesPage.svelte`**
   - Form with counters 60/300 and a hint below the text: « Pas de donnée personnelle, ni position ou code de nid. »
   - Audience: « Tout le monde » or grade checkboxes.
   - « Aperçu » → card plus counts from `/preview` → `Confirm.svelte` « Envoyer à N comptes (M appareils) ».
   - History table: date, auteur (or « Compte supprimé »), public, statut « Envoi en cours » / « Envoyé » / « Interrompu », comptes, appareils remis/échecs; « Charger plus »; « Rafraîchir » button (no polling).
2. **`routes.ts`:** add `{ path: '/admin/messages', load: () => import('./MessagesPage.svelte'), title: 'Messages aux membres', access: 'admin', narrowOk: true, nav: { group: 'admin', icon: MegaphoneIcon, order: 75, label: 'Messages', testid: TID.nav.messages } }`. Lazy-loaded, so `chunk.test.ts` and `scripts/size.mjs` (Administration ≤ 70 KiB) keep passing.
3. **`HealthPage.svelte`:** wide card « Notifications push » (APNs, FCM: configured or reason, environment/topic/project, devices, last and last failure with time, HTTP status, reason).
4. **`api.ts`:** the four calls. `adminMessage` maps `notification_duplicate` and `rate_limited`.
5. **`testids.ts`**
   - `nav.messages: 'admin.nav.messages'`
   - `messages: { screen:'admin.messages.screen', title:'admin.messages.title', body:'admin.messages.body', hint:'admin.messages.hint', audienceAll:'admin.messages.audience.all', audience:(g)=>`admin.messages.audience.${g}`, preview:'admin.messages.preview', previewCard:'admin.messages.preview.card', previewCounts:'admin.messages.preview.counts', send:'admin.messages.send', error:'admin.messages.error', history:'admin.messages.history', row:(id)=>`admin.messages.row.${id}`, more:'admin.messages.more', refresh:'admin.messages.refresh' }`
   - `health.push: 'admin.health.push'`, `health.pushApns: 'admin.health.push.apns'`, `health.pushFcm: 'admin.health.push.fcm'`
6. **Mock and e2e**
   - `web/e2e/support/mock/mock.js`: the four routes, idempotency, 409 and 429.
   - `web/e2e/p83_admin_messages.spec.ts`: `@web-mock` full flow, plus one `@web` real case (send to `admin` grade, history row, status card).
7. **Docs**
   - `docs/architecture.md` §8.9 rewritten.
   - `docs/qa/parcours.md`:
     - P59 updated (rows 5, 14 changed; new rows 19–24 with the S test names).
     - P60 renamed « Notifications (app) », steps P60.1–12: section, invitation card, kinds, test result `disabled` on the QA server without APNs/FCM, observer allowed, messages route.
     - New P83 (web), P84 (app: admin compose → preview → send; `obs_alice` reads it in « Messages reçus »; tapping `/messages/<id>` opens it).
     - New P85 (server, `notifications.rs` names).
     - Coverage matrix rows; grades matrix row « Messages aux membres, état des notifications » (admin with 2FA only).
   - `docs/privacy.md`:
     - processing row: push for all members who opt in, plus admin messages (legitimate interest, no personal data in content)
     - data table: `push_devices` for all members; `notification_preferences`; `admin_notifications` + recipients (author, audience, counts)
     - retention: messages 90 days; devices without the role-loss clause
     - recipients Apple/Google unchanged
     - item 14 for version `2026-12-25`
   - `site/privacy/index.html`: the same three rows (lines 42, 112, 145) plus the version.
   - `store/android/listing.md` line 60/69 and `store/ios/listing.md` line 57: « jeton de notification des membres qui activent les notifications », no longer admins only.
   - `docs/deploy/coolify.md` §4 ter: check via Administration › État › Notifications push.
   - Note in `store/sidestore` docs: notifications do not work in sideloaded iOS builds.

**Verify:**
```
cd web && pnpm install --frozen-lockfile && pnpm check && pnpm test && pnpm build && node scripts/size.mjs
npx @redocly/cli lint docs/api/openapi.yaml
qa/run.sh --only web-mock --scenario P83
qa/run.sh --only web --scenario P83
```
The last line needs S merged.

## 5. Order and merge

1. **Lead, step 0:** commit section 2 (paths, schemas, webhooks, error codes, reference.md section) and migration text 3 (as a spec in `docs/plan/requests/notifications.md`) on `main`. Branch all three worktrees from that commit.
2. **S, A and W in parallel.** No shared file:
   - S: `server/**` only
   - A: `app/**` only
   - W: `web/**`, `docs/**`, `site/**`, `store/**`
   - Only W touches `parcours.md`; it uses the test names and QA keys fixed above.
3. **Merge S first.** Then rebase A and W, run the real-server QA (`--only app`, `--only web`), and merge them in either order.

## 6. Risks and questions I resolved

1. **Privacy policy version.** Member tokens and stored admin messages are a material change, and `site/privacy` promises re-acceptance for those. I bump `PRIVACY_POLICY_VERSION` to `2026-12-25` (S: config + 2 test files; W: site/docs/store). Every member sees the consent screen once. **The lead must confirm or drop this.**
2. **The QA server has no APNs/FCM.** P60 checks the test outcome `disabled` and its text; real delivery stays manual on a device (listed as « non vérifiable » in P60).
3. **Restart during a send:** `interrupted` status, no resume, so no double sends. The admin can resend; the duplicate check skips interrupted rows.
4. **Large audiences** are sent one device at a time, which is fine for the expected volume (association). Counts are written after each device.
5. **Recipients are resolved at send time** and include the author. Re-reading ignores preferences, since preferences only control the push.
6. **The author's pseudonym is joined live,** never copied. An erased author gives null, shown as « Compte supprimé ».
7. **`/admin/push/status` keeps last outcomes in memory** (gone after a restart; `since` says so). Device counts come from the DB.
8. **iOS scene lifecycle:** token forwarding through `addApplicationDelegate` cannot be checked without Xcode. The test button and the status page now show it on a real device. There is no iOS code change, so no dry run unless that turns out broken.
9. **Older app versions** ignore `/messages/...` routes (`adminPathForPushRoute` returns null) and still display the notification. Compatible.
10. **The registration alert still fires at `/auth/register`,** even when the membership card is not uploaded yet. Unchanged on purpose: out of scope.

### Critical files for implementation
- /home/basile/Documents/Github/perso/busardapp/server/src/push/mod.rs
- /home/basile/Documents/Github/perso/busardapp/server/src/routes/push_devices.rs (and the new server/src/routes/notifications.rs)
- /home/basile/Documents/Github/perso/busardapp/app/lib/core/push/push_controller.dart
- /home/basile/Documents/Github/perso/busardapp/app/android/app/src/main/kotlin/org/sauvbusard/app/PushNotifications.kt
- /home/basile/Documents/Github/perso/busardapp/docs/api/openapi.yaml
- /home/basile/Documents/Github/perso/busardapp/web/src/features/admin/routes.ts

## Écarts

- Serveur : `POST /admin/notifications` vérifie dans l'ordre id existant (200), validation (422), doublon (409), rafale (429), car un doublon ou une rafale n'a de sens que pour un corps valide.
- Serveur : `Kind::RegistrationPending` porte `pending` (`RegistrationPending { pending }`), nécessaire aux corps de l'inscription, inchangés.
- Serveur : `POST /me/push-devices/test` vérifie les appareils (409 `no_push_device`) avant la limite de 30 s, pour qu'un 409 ne consomme pas la fenêtre.
- Serveur : `docs/api/openapi.yaml` ajoute `notification_preferences`, `push_devices` et `admin_notifications_authored` à `MeExport` ; la description de `setRole` ne dit plus que quitter `admin` supprime les appareils.
- Serveur : `fcm::message(token, &Kind)` remplace l'ancien `fcm::message(token, title, body, route, pending)` ; `apns::send` reçoit `collapse_id`.
Branche `feat/notifications-web` (agent W).

- `Confirm.svelte` gagne une prop facultative `confirmTestid` (défaut `admin.confirm`) pour que le bouton de confirmation du message porte `admin.messages.send`. « Aperçu » (`admin.messages.preview`) ouvre directement la confirmation, qui contient la carte du message (`admin.messages.preview.card`) et les nombres (`admin.messages.preview.counts`) : il n'y a pas d'étape d'aperçu séparée avant la confirmation.
- Historique : pages de 20 messages (`limit=20`), tableau simple (pas de `DataTable`), pour rester sous le budget du chunk Administration.
- Message d'erreur `rate_limited` du site (`adminMessage`) : « Un message vient d'être envoyé : patientez une minute avant d'en envoyer un autre. »
- `docs/privacy.md` : l'entrée pour la version `2026-12-25` est l'élément 15 (l'élément 14 existait déjà pour `2026-12-24`) ; `docs/architecture.md` : défaut `PRIVACY_POLICY_VERSION` passé à `2026-12-25`.
- `docs/qa/parcours.md` : les étapes P60.1 à 12 et P84.1 à 7 sont rédigées d'après le plan sans avoir vu les tests de l'agent A ; `app/integration_test/p60_push_test.dart` et `p84_admin_messages_test.dart` doivent porter exactement ces numéros d'étape (P60.01 à P60.12, P84.01 à P84.07) et ces clés, sinon aligner le livre au merge. P85 : 13 lignes, une par test de `server/tests/notifications.rs`, dans l'ordre du plan.
- `docs/install/sidestore.md` : la note « pas de notifications push » est reformulée (build re-signé : jeton refusé par Apple) ; pas de fichier sous `store/sidestore/`.
### App (agent A)

- Contrat serveur : aucun écart.
- Le test de notification passe par `PushController.sendTest()` (il doit oublier l'appareil `gone`), pas par `NotificationsRepository`.
- `PushState.invitable` porte l'invitation ; `pushInviteNoticeFor(ref, onMap:)` prend l'indicateur « sur la carte » en paramètre.
- `ApiClient.patch` ajouté ; `pushPlatformProvider` ne renvoie plus `FakePushPlatform` sous `fakeDevice` (sinon l'invitation apparaît sur la carte dans tous les tests et scénarios QA) : P60 et P84 l'injectent explicitement.
- Public d'un message dans l'app : « Tout le monde » = aucun grade coché (interrupteur non décochable seul) ; l'aperçu est donc actif sans grade, contrairement à P84.3 du livre.
- Texte du résultat `disabled` : « Le service de notification de cette plateforme n'est pas configuré sur le serveur. »
- P60.11 crée un message (admin_dan, API) et P84.01 attend un historique vide : à exécuter sur un serveur QA neuf par scénario, ou retirer l'attente « vide ».
- P84.06 suppose que le doublon (409) est contrôlé avant le délai de 60 s (429).
