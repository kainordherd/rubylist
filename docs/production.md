# Production Configuration

## Required Services

- Ruby 4.0.5 through mise or an equivalent runtime.
- PostgreSQL for all durable business data.
- Redis for Sidekiq only.
- Postmark inbound and outbound server.
- Persistent shared storage for `EMAIL_ATTACHMENT_STORAGE_ROOT`, or a mounted volume with backups.

## Environment

Use environment variables or Rails credentials. Development defaults are listed in `.env.example`; production defaults are listed in `.env.prod.example`.

- `APP_URL`: canonical HTTPS origin used for archive and unsubscribe links.
- `MAIL_DOMAIN`: list domain, for example `lists.example.com`.
- `POSTMARK_SERVER_TOKEN`: Postmark server token for outbound mail.
- `INBOUND_MAIL_DOMAIN`: dedicated inbound subdomain, for example `lists.example.com`.
- `POSTMARK_MESSAGE_STREAM`: fallback Postmark outbound stream.
- `POSTMARK_SYSTEM_MESSAGE_STREAM`: stream for login, invitation, notification, moderation, and rejection notices.
- `POSTMARK_DISCUSSION_MESSAGE_STREAM`: stream for discussion-list distribution mail.
- `POSTMARK_WEBHOOK_VERIFY_IP`: optional Postmark webhook source IP verification. Defaults to `false`; set to `true` to require an allowed Postmark source IP.
- `POSTMARK_WEBHOOK_IP_HEADER`: optional request header used as the source IP when `POSTMARK_WEBHOOK_VERIFY_IP=true`, for example `CF-Connecting-IP` or `X-Forwarded-For` behind a proxy that overwrites the header.
- `DATABASE_URL` or the production database fields in `config/database.yml`.
- `REDIS_URL`: Redis used by Sidekiq.
- `ADMIN_EMAIL`: first admin created by `bin/rails db:seed`.
- `EMAIL_ATTACHMENT_STORAGE_ROOT`: persistent attachment storage path.

## Deploy Order

1. Provision PostgreSQL and Redis.
2. Configure Rails secrets and all environment variables in `.env.prod`.
3. Pull the release image with `docker compose --env-file .env.prod pull`.
4. Start the stack with `docker compose --env-file .env.prod up -d`.
5. Let the one-shot `migrate` service finish successfully before `app` and `worker` start.
6. Run `docker compose --env-file .env.prod run --rm app bin/rails db:seed` after first deploy or when seed data intentionally changes.
7. Configure Postmark webhooks after the web origin is reachable.

The default production compose file runs:

- `migrate`: `bin/rails db:migrate`
- `app`: `bin/rails server -b 0.0.0.0`
- `worker`: `bundle exec sidekiq -C config/sidekiq.yml`

Pushing any tag publishes `ghcr.io/kainordherd/rubylist` and creates a GitHub Release. The release workflow builds a single Linux image with BuildKit cache and no multi-architecture emulation so tag publishing stays fast.

## Postmark Setup

Configure and verify the sending domain in Postmark:

- SPF for the sending domain.
- DKIM for the sending domain.
- A Postmark-managed Return-Path / bounce domain such as `pm-bounces.lists.example.com`.
- DMARC policy aligned with the app-owned sender domain.

Configure one Postmark Inbound domain for the dedicated inbound subdomain, for example `lists.example.com`. Every discussion-group address under that domain routes through the same Postmark Inbound setup and the same Rails endpoint. Creating a discussion group is application-only: admins create the group in Rails, Rails stores the slug-derived address such as `engineering@lists.example.com`, and no per-list Postmark configuration is required.

Use one external Postmark webhook endpoint for inbound, delivery, bounce, spam complaint, suppression, and future Postmark events:

- `POST /webhooks/postmark`

Use HTTPS. Webhook verification is disabled by default. To enable source IP verification, set `POSTMARK_WEBHOOK_VERIFY_IP=true`; requests are then accepted only when the source IP is one of `3.134.147.250`, `50.31.156.6`, `50.31.156.77`, or `18.217.206.57`. No bearer token or Basic Auth credential is checked.

By default Rails uses `request.remote_ip`. When the app is behind nginx, Cloudflare, or another reverse proxy, set `POSTMARK_WEBHOOK_IP_HEADER` to a proxy-overwritten header such as `CF-Connecting-IP` or `X-Forwarded-For`. Do not trust a client-controlled header directly. Webhook requests are recorded in `webhook_events` before processing, so failed events can be replayed with the stored raw payload and parsed payload.

## Inbound Processing Contract

Inbound webhooks are persisted before asynchronous processing. The path is `Postmark webhook -> InboundEmailRouter -> RecipientResolver -> group / command / moderation / unknown route`. The resolver accepts arbitrary group slugs and plus-address commands under `INBOUND_MAIL_DOMAIN`, including `group@domain`, `group+unsubscribe-token@domain`, `group+moderate-token@domain`, and `group+thread-token@domain`.

Inbound processing rejects auto-submitted mail, list-loop mail, reflected Rubylist delivery headers, duplicate `Message-ID`s, recent duplicate content without a stable `Message-ID`, and mail with explicit DMARC failure. Accepted mail is checked against the group posting policy, archived as plain text, linked to a thread primarily through `Message-ID`, `In-Reply-To`, and `References`, and then queued for moderation or Sidekiq fan-out. Tokenized reply addresses are command/fallback metadata, not the primary threading mechanism.

Application-level rejection never uses a non-200 webhook response. Unknown addresses, unauthorized senders, spam, auto-replies, duplicates, loops, malformed messages, rejected posts, invalid unsubscribe tokens, and unknown Postmark payloads are recorded on the webhook event with an explicit business status and reason. The endpoint returns `200 OK` after verification, persistence, and enqueueing.

Email unsubscribe commands require a signed list-unsubscribe token in the plus address. Bare `group+unsubscribe@domain`, invalid tokens, expired tokens, and tokens that do not belong to the sender's active membership are rejected and recorded. Email moderation commands are currently unsupported record-only events; moderation approval and rejection must happen in the admin UI until a signed moderation-command flow is implemented.

If one inbound email targets more than one discussion group, Rubylist does not broadcast to multiple groups. It deterministically rejects the post, records the affected recipients and group IDs on the webhook event, and archives a rejected message against the first resolved group for operator inspection.

## Moderation Contract

Moderation records are durable and visible in the admin backend. Decisions are accepted only while a record is pending; duplicate submissions after approval or rejection are ignored, logged to `operation_logs`, and do not enqueue another distribution job. Approved messages are archived and distributed through Sidekiq. Rejected messages remain archived as rejected records and are not distributed.

## Email Delivery Contract

Rubylist does not impersonate the original author in `From`. Discussion mail uses an app-owned sender such as:

`Original Author via Engineering <engineering@lists.example.com>`

Replies go to the group posting address through `Reply-To`. Outbound messages include `List-Id`, `List-Post`, `List-Unsubscribe`, `List-Unsubscribe-Post`, and `List-Archive`. The original author address is stored on the archived message rather than used as the actual sender address, preserving SPF, DKIM, and DMARC alignment for the list domain.

Each outbound message sends `X-PM-Metadata-delivery-record-id`, which Postmark returns in webhook metadata so delivery, bounce, complaint, and suppression events can be applied to the exact `delivery_records` row. Successful Postmark handoff changes a delivery record to `submitted`, stores the Postmark response payload, and preserves Postmark `MessageID` when the provider returns it. A submitted delivery without a provider message id is logged as an operation warning because webhook correlation will depend on metadata alone. Final delivery, bounce, complaint, and suppression states are driven by webhooks.

System/account emails use authenticated app-owned senders such as `system@lists.example.com`, `login@lists.example.com`, and `notifications@lists.example.com`. Mailer templates remain plain text only.

## Authentication Operations

Login links and verification codes expire, can be consumed once, and are stored only as HMAC digests. Issued, consumed, expired, replayed, and invalid attempts are written to `audit_logs`. Audit metadata deliberately records the login method, email when known, and failure reason, but not the raw token or verification code.

## Queues

Sidekiq queues are configured in `config/sidekiq.yml`:

- `critical`
- `inbound`
- `outbound`
- `notifications`
- `maintenance`

Run at least one Sidekiq process. Scale `outbound` workers horizontally when fan-out latency grows. Keep web and Sidekiq releases on the same code revision during migrations.

Maintenance jobs in this codebase:

- `Auth::CleanupExpiredChallengesJob`
- `Email::CleanupOldWebhookEventsJob`
- `Email::RecoverDeliveryQueueJob`
- `Email::ReplayWebhookEventsJob`

Schedule them with your platform scheduler or cron:

```sh
bin/rails rubylist:maintenance:enqueue
bin/rails rubylist:maintenance:cleanup_auth_challenges
bin/rails rubylist:maintenance:cleanup_webhook_events
bin/rails rubylist:maintenance:recover
```

Admins can also enqueue cleanup and recovery jobs from the system status page.

## Rate Limiting

`Rack::Attack` throttles login attempts by IP and email and throttles Postmark webhook volume by IP. Tune the limits in `config/initializers/rack_attack.rb` for your traffic and Postmark retry behavior.

## Attachments

Inbound attachments are accepted only when both size and MIME type are allowed by the group. Accepted files are stored under `EMAIL_ATTACHMENT_STORAGE_ROOT` and downloaded with `Content-Disposition: attachment`. Dangerous content is not rendered inline. Back up the attachment store together with PostgreSQL.

## Logs And Operations

Use structured platform logs for Rails and Sidekiq stdout. Application-level operation events are stored in `operation_logs`; audit-sensitive state changes are stored in `audit_logs`. Admins can inspect the latest audit and operation log entries in the admin backend. Delivery records, webhook events, and suppressions have dedicated admin pages for manual inspection and handling. Delivery jobs first claim a durable `delivery_records` row as `delivering`, which prevents duplicate Sidekiq jobs from sending the same recipient message at the same time. Manual delivery retry resets attempts and requeues a Sidekiq delivery job. Manual suppressions prevent future fan-out to the address and mark matching memberships undeliverable; resolving a suppression does not automatically reactivate memberships, so an admin must explicitly reactivate the affected membership after verifying the address. The admin system page shows recent failed webhooks, failed deliveries, operation logs, Sidekiq queue health, Sidekiq retry/dead counts, and key counts. Operators can retry failed delivery records, replay individual webhook events, bulk-replay failed or stale webhook events, recover queued delivery jobs from durable records, and enqueue routine maintenance jobs from that page. Replays use the persisted `webhook_events.raw_payload` and `webhook_events.payload`, which keeps external webhook handling testable and recoverable. Duplicate webhook jobs skip events that are already processed or currently being processed; a processing event older than 30 minutes can be reclaimed by a retry or manual replay.

Alert on:

- Sidekiq queue latency.
- Sidekiq retry/dead job growth.
- `webhook_events.failed` growth.
- `delivery_records.retry_exhausted` growth.
- High bounce or complaint rates.
- PostgreSQL connection saturation and replication lag.
- Redis memory pressure.
- Attachment storage capacity.

## Backups And Recovery

Back up PostgreSQL with point-in-time recovery if available. Back up attachment storage on the same retention schedule. Redis does not hold durable business state; losing Redis loses queued jobs, so run `bin/rails rubylist:maintenance:recover` or use the admin system page to replay recoverable webhook events and re-enqueue recoverable `queued`, `failed`, or stale `delivering` delivery records.

Recovery checklist:

1. Restore PostgreSQL.
2. Restore attachment storage.
3. Boot web and Sidekiq.
4. Run `bin/rails rubylist:maintenance:status`.
5. Run `bin/rails rubylist:maintenance:recover` or enqueue the recovery jobs from the admin system page.
6. Confirm Postmark webhooks are active.

## Capacity Planning

Plan database indexes and Sidekiq capacity around messages per day, average group size, and attachment volume. Fan-out creates one `delivery_records` row per recipient. A post to a 10,000 member list creates 10,000 outbound jobs and records. Scale outbound workers, database connections, and Postmark sending limits accordingly.

## Security Notes

- If `POSTMARK_WEBHOOK_VERIFY_IP=true`, make sure any configured `POSTMARK_WEBHOOK_IP_HEADER` is overwritten by the reverse proxy and cannot be supplied directly by clients.
- Do not store login tokens or codes in plaintext.
- Use HTTPS and secure cookies in production.
- Keep `SYSTEM_MAIL_FROM`, `LOGIN_MAIL_FROM`, `NOTIFICATIONS_MAIL_FROM`, and all group posting addresses on Postmark-authenticated domains.
- Keep admin creation restricted to deployment-time seeding or database-managed role changes.
