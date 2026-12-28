# Tabled

Tabled is a production-minded Ruby on Rails application for student organizations to manage rosters, gatherings, attendance, announcements, reports, and semester records.

It is focused on realistic student organization operations: keeping rosters current, inviting members, recording RSVPs and check-ins, communicating with members, exporting semester records, and giving future officers a readable handoff.

Production deployment can be found at: <https://tabled-production.up.railway.app/>

## Screenshots

![Landing Page](docs/screenshots/landing.png)
![Organization Dashboard](docs/screenshots/dash.png)
![Gathering Screenshot](docs/screenshots/gathering.png)
![Bulletin Screenshot](docs/screenshots/bulletin.png)
![Semester Report Screenshot](docs/screenshots/report.png)
![Log Book Screenshot](docs/screenshots/log.png)

## Why I built this

Student organizations often run on spreadsheets, group chats (such as GroupMe), copied forms, and institutional memory. Tabled explores what a focused, campus-native operations tool could look like for officers who need to keep a semester moving without turning club work into generic business software.

The application goes beyond simple CRUD with role-based access, organization scoping, CSV import/export, attendance workflows, public demo protections, and deployment-oriented configuration.

## Core features

- Multi-tenant organization workspaces with owner, officer, coordinator, and member roles
- Member rosters with search, filtering, pagination, and individual member records
- Email invitations, secure invitation acceptance, and reusable member-only join links
- CSV roster import that creates pending invitations and reports skipped or invalid rows
- Gatherings with RSVPs, capacity/deadline behavior, self check-in windows, manual attendance, attendance notes, and CSV exports
- Member-facing attendance history and organization-scoped communication preferences
- Bulletin announcements with all-member, officer, RSVP, and checked-in attendee audiences
- Optional announcement email delivery with delivery records and preference-based skips
- Semester reports with roster, participation, and event summary CSV exports
- Workspace administration: settings, ownership transfer, leave flow, archive/restore, and permanent deletion for archived organizations
- Organizer-only Log Book/activity trail for important member, gathering, attendance, announcement, report, and settings activity
- Small public demo seed, read-only public demo mode, and an opt-in large demo seed for screenshots and pagination testing

## Tech stack

- Ruby 3.4.9
- Rails 8.1.4.1
- PostgreSQL
- Hotwire: Turbo and Stimulus
- Tailwind CSS via `tailwindcss-rails`
- Import maps and Propshaft
- Solid Queue, Solid Cache, and Solid Cable
- Minitest, Capybara, and Selenium
- RuboCop, Brakeman, and Bundler Audit
- Dockerfile and Kamal deployment configuration

See the [setup guide](docs/setup.md) for local development, testing, deployment, and demo maintenance.
