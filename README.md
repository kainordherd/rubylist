# Rubylist

Rubylist is a Rails + PostgreSQL + Postmark discussion mailing list application.
It is designed for group discussion by email, not marketing/newsletter delivery.

Core properties:

- Rails server-rendered UI with minimal JavaScript and no SPA framework.
- PostgreSQL stores users, groups, memberships, archives, deliveries, moderation, webhooks, suppressions, audit logs, and operation logs.
- Postmark handles inbound webhooks and outbound delivery.
- Sidekiq handles inbound processing, distribution fan-out, recipient delivery, notifications, retries, bounce/complaint/suppression processing, and cleanup.
- Redis is used only by Sidekiq and short-lived job state.
- System emails are plain text only.

## Local setup

Ruby is managed by `mise`; this repo is pinned to Ruby `4.0.5`.

```sh
bundle install
bin/rails db:prepare
ADMIN_EMAIL=admin@example.com bin/rails db:seed
bin/rails server
bundle exec sidekiq -C config/sidekiq.yml
```

For Docker-based local development:

```sh
cp .env.example .env
docker compose -f docker-compose.yml -f docker-compose.dev.yml up --build
```

The `migrate` service runs `bin/rails db:prepare` before the Rails `app`
service starts. The default stack also starts Sidekiq as `worker`.
Development mail defaults to file delivery, so login links and verification
codes are written to `tmp/mail/<recipient>`. Set `MAIL_DELIVERY_METHOD=postmark`
with a real `POSTMARK_SERVER_TOKEN` when you want development to send through
Postmark.

If you run Rails directly on the host, start only PostgreSQL and Redis with
`docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d postgres redis`,
then use `DATABASE_URL=postgres://rubylist:rubylist@localhost:5432/rubylist_development`.
For tests, use `DATABASE_URL=postgres://rubylist:rubylist@localhost:5432/rubylist_test bin/rails test`.
If those host ports are already taken, set `POSTGRES_PORT` and `REDIS_PORT`
when starting compose and use the matching port in `DATABASE_URL`.

## Test and verification

```sh
bin/rails zeitwerk:check
bin/rails test
bin/rubocop
bin/brakeman
```

See [docs/production.md](docs/production.md) for deployment, Postmark, DNS,
operations, backup/recovery, and capacity planning.

## Releases

Pushing any tag creates a GitHub Release and publishes the Docker image to
GHCR as `ghcr.io/kainordherd/rubylist:<tag>`, the same tag without a leading
`v`, and `latest`.
