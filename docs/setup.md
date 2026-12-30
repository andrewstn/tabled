# Tabled setup and maintenance

[Back to the project overview](../README.md)

## Local setup

Install Ruby 3.4.9 and PostgreSQL. Make sure PostgreSQL is running, then:

```bash
bundle install
bin/rails db:create db:migrate db:seed
bin/dev
```

Open [http://localhost:3000](http://localhost:3000).

The default seed creates a Buckeye Film Society demo workspace. Choose **Enter demo workspace** on the sign-in page to open it directly. The button appears when the active workspace has an owner marked as a demo account. Demo accounts cannot sign in through the member password form, even if they still have an old shared password.

Development email delivery is file-based; messages are written under `tmp/mails`.

## Seed data

The default seed is the small demo seed:

```bash
bin/rails db:seed
```

It creates a Buckeye Film Society workspace with members, roles, invitations, recruitment links, gatherings, RSVP and attendance records, bulletin posts, delivery records, Log Book entries, and one archived demo organization.

For local screenshots, pagination checks, and large-roster UI testing, load the opt-in large demo seed:

```bash
SEED=large_demo bin/rails db:seed
# or
bin/rails seed:large_demo
```

The large seed creates deterministic fake campus data. It is blocked in production unless `ALLOW_LARGE_DEMO_SEED=true` is set intentionally.

### Local portfolio screenshots

Start local PostgreSQL, then run `bin/portfolio`. On first use choose a password for `andrew.stoneman@example.test`. Open [member sign-in](http://127.0.0.1:3100/session/new) in a private window. No environment exports are needed.

| Command | Effect |
| --- | --- |
| `bin/portfolio` | Reopens the verified workspace with your current permissions. If you left the club, signing in will not restore membership. |
| `bin/portfolio refresh` | Rebuilds generated records in place only if the original account is still an owner and the inventory matches. Even a new log entry can block refresh. |
| `bin/portfolio reset` | Renames the whole database to a timestamped backup, then creates and launches a clean Buckeye Vinyl Society with the original login as owner. |

Stop the server with Ctrl+C and close other connections before resetting. Run reset as the local PostgreSQL owner of `tabled_portfolio_development`. Save the backup name printed by the launcher. Backups remain on the same PostgreSQL instance and are never pruned automatically.

To return to a backup, close all portfolio sessions and connect to the **local** `postgres` maintenance database using the socket and port printed by the launcher. In a single transaction, rename the current `tabled_portfolio_development` database to an unused name, then rename the saved backup to `tabled_portfolio_development`. If creation of the new database failed and the original name is free, only the second rename is needed. Run `bin/portfolio` to reopen it.

## Tests and checks

Run the Rails test suite:

```bash
bin/rails test
```

Run browser-backed system tests:

```bash
bin/rails test:system
```

Run style, security, and dependency checks:

```bash
bin/rubocop
bin/brakeman --no-pager
bin/bundler-audit
```

## Environment variables

Local development works without extra environment variables when PostgreSQL is available.

| Variable | Purpose |
| --- | --- |
| `RAILS_MASTER_KEY` | Decrypts Rails credentials in production. Never commit `config/master.key`. |
| `TABLED_DATABASE_PASSWORD` | PostgreSQL password used by the production database config. |
| `TABLED_HOST` | Canonical production host for host authorization and generated mailer links. |
| `TABLED_PROTOCOL` | Protocol for generated mailer links, usually `https`. |
| `TABLED_ASSUME_SSL` | Controls `config.assume_ssl`; defaults to `true` in production. |
| `TABLED_FORCE_SSL` | Controls `config.force_ssl`; defaults to `true` in production. |
| `TABLED_SOLID_QUEUE_IN_PUMA` | Set to `true` only after Solid Queue tables are prepared and Puma should run the queue supervisor. |
| `RAILS_LOG_LEVEL` | Rails log level; defaults to `info`. |
| `RAILS_MAX_THREADS` | Puma thread count and database max connection baseline. |
| `WEB_CONCURRENCY` | Optional Puma worker process count. |
| `JOB_CONCURRENCY` | Optional Solid Queue process count. |
| `PORT` | Runtime port used by Puma; defaults to `3000`. |
| `SEED` | Selects a seed file, such as `large_demo`; defaults to `demo`. |
| `ALLOW_LARGE_DEMO_SEED` | Must be `true` to run the large demo seed in production. |

Optional SMTP settings can be added through environment variables or Rails credentials. The current production configuration documents SMTP but does not commit a provider or secrets.

## Deployment notes

The repository includes a production Dockerfile and Kamal configuration.

For Kamal-style deployment:

1. Replace the placeholder image, server, registry, and host values in `config/deploy.yml`.
2. Export required secrets or add them to your deployment secret manager:

   ```bash
   export RAILS_MASTER_KEY=...
   export TABLED_DATABASE_PASSWORD=...
   ```

3. Confirm `TABLED_HOST` matches the public hostname.
4. Run `bin/kamal setup` for the first deploy.
5. Run `bin/kamal deploy` for later deploys.

The `/up` health check is available for platform probes. Production uses Solid Queue, Solid Cache, and Solid Cable with separate configured databases. Active Storage uses local disk in the current demo deployment; a durable object store can be added later if uploads become part of the product.

Railway deployment is also supported by the app shape: use the Dockerfile or Rails service, provide production environment variables, attach PostgreSQL, and run the same database and demo tasks described below.

## Self-hosted type

The editorial serif is [Gelasio](https://github.com/SorkinType/Gelasio), distributed under the [SIL Open Font License 1.1](../app/assets/fonts/gelasio/OFL.txt). The normal variable font and bold italic wordmark ship as WOFF2 files in `app/assets/fonts/gelasio`. Propshaft fingerprints them with the stylesheet. No font service or extra production build step is needed.

The sources are the [Google Fonts Gelasio files](https://github.com/google/fonts/tree/main/ofl/gelasio). To reproduce the WOFF2s with FontTools and Brotli in a temporary directory, run the following commands against the downloaded sources. Retain the license when updating the files.

```bash
fonttools ttLib.woff2 compress 'Gelasio[wght].ttf' -o gelasio.woff2
fonttools varLib.instancer 'Gelasio-Italic[wght].ttf' wght=700 -o bold-italic.ttf
fonttools ttLib.woff2 compress bold-italic.ttf -o gelasio-bold-italic.woff2
```

## Public demo maintenance

Seed the demo workspace once using the following command.

```bash
bin/rails db:seed
```

Demo accounts are always read-only, including in local development. Visitors can browse the workspace and sign out. No environment variable is required.

For an existing installation, run the following once after deploying the updated seed. Then schedule the same command daily in a Railway cron service using the same release and database as the web service. For example, use `15 0 * * *` for 00:15 UTC with the current Rails time zone. No schedule is installed by this repository.

```bash
bin/rails demo:refresh
```

Each refresh updates the existing demo records. The film night falls on the first Friday of a month with a full day to RSVP. The camera workshop falls on Saturday and the editing lab on Wednesday. Dates move forward on refresh. The demo club term uses the same calendar as the folder tab. Refreshing also updates notices, RSVPs, example delivery records and activity without sending mail.

Verify through **Enter demo workspace** that there are three upcoming gatherings, one recent unmarked screening, a pinned notice and a current semester label. Check the job logs after the first scheduled run. If the job stops, dates will age normally.

The small seed checks the existing demo owner, membership flags and reserved user emails inside a transaction. A conflicting workspace or account aborts the refresh. Investigate the reported collision before retrying. Never convert a real user or organization into demo data. The separate large seed is for local testing.

Keep `TABLED_SOLID_QUEUE_IN_PUMA=false` or unset until the Solid Queue production tables are prepared.

## Architecture notes

- Organization scoping is enforced through slug-based lookup, membership checks, and organization-scoped associations.
- Authorization is role-based: owners and officers manage most organization operations; coordinators help with organizer workflows; members receive member-facing access.
- Invitations store secure token digests. Reusable join links use signed IDs instead of persisted raw tokens.
- RSVP records are separate from attendance records, so intent and actual participation can differ.
- Check-in codes are digest-backed and only shown when opened or regenerated.
- Announcements support all-member, officer, event RSVP, and checked-in attendee audiences. Email delivery respects membership-scoped communication preferences.
- Roster import, report exports, attendance exports, and member records are organization-scoped and authorization-protected.
- Activity logging goes through `ActivityLog`, stores readable summaries, and filters sensitive metadata keys.
- Public demo mode blocks unsafe requests for seeded demo accounts while leaving normal users and read-only browsing available.
- Archived organizations keep their records, block new activity, remain visible from the organizations page, and can be permanently deleted by owners.

## Known limitations and future work

- Production SMTP provider setup is not included yet. Consequently, invitation emails do not work on production, but organizations can still be joined via recruitment links!
- Local Active Storage is used for the current demo deployment.
- Recurring gatherings, QR-code generation, calendar integrations, attachments, charts, XLSX import, read receipts, social profiles, avatars, bios, and public user profile pages are intentionally out of scope. I want Tabled to feel entirely focused on actual organizational functionality and less social-media-y.
- Check-in codes are shown only when opened or regenerated; Tabled does not retain a recoverable raw code.

See [docs/project_brief.md](project_brief.md) for broader product and visual direction.
