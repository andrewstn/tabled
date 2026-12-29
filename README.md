# Tabled

Tabled helps student clubs plan gatherings, take attendance, and hand a semester’s records to the next group of officers.

At Ohio State, I saw how easily a room change or a signup list could get buried in GroupMe. I built Tabled to give club decisions and records a place to live after the conversation moved on.

**[Try the live demo](https://tabled-production.up.railway.app/)** - [Local setup](docs/setup.md) - [CI runs](https://github.com/andrewstn/tabled/actions/workflows/ci.yml)

Choose **Enter demo workspace** to browse the fictional Buckeye Film Society without an account. Open a gathering to see its RSVPs, then visit **Semester report** to see how attendance adds up. The public demo is read-only.

![Organization dashboard with upcoming gatherings, a pinned bulletin post, and attendance follow-up](docs/screenshots/dash.png)

## Running a club

- **Bring members in.** Import a CSV roster, share a recruitment link, and assign roles within each organization.
- **Plan a gathering.** Set a capacity and RSVP deadline. Members can respond ahead of time and check in during the window an organizer opens.
- **Reach the right people.** Pin a notice for the whole club, send a room change to everyone who responded, or follow up with the people who attended.
- **Hand over the records.** Review the Log Book, export participation records, and transfer ownership when officers change.

The folder tabs, sign-in sheets, and bulletin board take their cues from a campus club office.

<details>
<summary>See the sign-in page, a gathering, the bulletin, and a semester report</summary>

![Tabled member sign-in](docs/screenshots/landing.png)

![Gathering details and RSVP controls](docs/screenshots/gathering.png)

![Club announcements on the bulletin](docs/screenshots/bulletin.png)

![Semester report showing membership and attendance totals](docs/screenshots/report.png)

![Mobile interface display](docs/screenshots/mobile.png)

</details>

## Engineering decisions

**The last available seat.** To handle simultaneous RSVPs, [RsvpUpdater](app/services/rsvp_updater.rb) locks the gathering while it checks capacity and saves the response. Changing an RSVP from attending to maybe frees a spot. The [RSVP tests](test/services/rsvp_updater_test.rb) cover capacity, deadlines, and organizer overrides.

**RSVPs and attendance.** Someone can sign up and miss a meeting, or walk in without an RSVP. Tabled stores both records separately. For an attendee follow-up, the [audience resolver](app/services/announcement_audience_resolver.rb) selects club members marked present or late.

**Roles per club.** The [authorization policies](app/policies) check a person’s membership in the current organization. Someone can coordinate one club and be a regular member of another.

## Development

Tabled runs on Ruby on Rails 8 and PostgreSQL, with Hotwire (Turbo and Stimulus) and Tailwind CSS. The live app runs on Railway.

For a fresh local checkout, install Ruby 3.4.9, start PostgreSQL, and run the following from the repository root.

```sh
bundle install
bin/rails db:create db:migrate db:seed
bin/dev
```

Open [localhost:3000](http://localhost:3000) and choose **Enter demo workspace**. Local email goes to `tmp/mails`. On the hosted app, use recruitment links to invite members. Email invitations are currently disabled there.

Run `bin/rails test` for the Rails suite and `bin/rails test:system` for browser tests. The [CI workflow](.github/workflows/ci.yml) also runs RuboCop, Brakeman, Bundler Audit, and an import map audit.

See the [setup and maintenance guide](docs/setup.md) for additional seed options, deployment, and public demo maintenance.
