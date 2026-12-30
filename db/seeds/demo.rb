# Refresh only the two known demo workspaces. A slug or email alone never
# establishes ownership. Roll back the whole refresh on any collision.
ApplicationRecord.transaction(requires_new: true) do
  today = Date.current
  organization, archived_organization = %w[buckeye-film-society archived-film-committee].map do |slug|
    workspace = Organization.lock.find_or_initialize_by(slug: slug)
    if workspace.persisted?
      demo_owner = workspace.memberships.owner.joins(:user).exists?(users: { email_address: "demo-owner@example.test", demo_account: true })
      unless demo_owner && !workspace.users.exists?(demo_account: false)
        raise "Demo refresh stopped: #{slug} is not an isolated demo workspace."
      end
    end
    workspace
  end

  demo_user = lambda do |attributes|
    user = User.lock.find_or_initialize_by(email_address: attributes.fetch(:email_address))
    if user.persisted?
      unless user.demo_account? && user.memberships.exists?(organization: organization)
        raise "Demo refresh stopped: a reserved email belongs to an unrelated account."
      end
    else
      user.password = SecureRandom.hex(24)
      user.demo_account = true
    end
    user.update!(name: attributes.fetch(:name))
    user
  end

  demo_users = [
    { name: "Avery Thompson", email_address: "demo-owner@example.test" },
    { name: "Maya Patel", email_address: "maya.member@example.test" },
    { name: "Theo Brooks", email_address: "theo.member@example.test" },
    { name: "Nina Alvarez", email_address: "nina.member@example.test" }
  ].to_h do |attributes|
    [ attributes[:email_address], demo_user.call(attributes) ]
  end

  organization.update!(
    name: "Buckeye Film Society",
    description: "A campus film society for watching, discussing, and making films together all semester.",
    contact_email: "film-society@example.test",
    website_url: "https://film-society.example.test",
    meeting_note: "Student Union screening room on First Fridays",
    current_semester_label: ApplicationController.helpers.current_semester_label(today)
  )

  legacy_demo_emails = [
    "prospective.member@example.com",
    "new.officer@example.com"
  ]

  organization.memberships
    .joins(:user)
    .where(users: { email_address: legacy_demo_emails })
    .or(
      organization.memberships
        .joins(:user)
        .where("users.email_address ~ ?", '^[^.@]+\.[^.@]+\.[0-9]{3}@example\.edu$')
    )
    .or(
      organization.memberships
        .joins(:user)
        .where("users.email_address LIKE ?", "film.member.%@example.test")
    )
    .destroy_all

  organization.invitations
    .where("lower(email) IN (?)", legacy_demo_emails)
    .destroy_all

  roles_by_email = {
    "demo-owner@example.test" => :owner,
    "maya.member@example.test" => :officer,
    "theo.member@example.test" => :coordinator,
    "nina.member@example.test" => :member
  }

  roles_by_email.each do |email_address, role|
    membership = Membership.find_or_initialize_by(
      user: demo_users.fetch(email_address),
      organization: organization
    )
    membership.update!(role: role)
  end

  Membership.find_by!(organization: organization, user: demo_users.fetch("nina.member@example.test")).update!(
    announcement_emails_enabled: false,
    event_reminder_emails_enabled: true,
    recruitment_emails_enabled: false
  )

  roster_people = [
    { name: "Jordan Lee", email_address: "jordan.lee@example.edu" },
    { name: "Priya Shah", email_address: "priya.shah@example.edu" },
    { name: "Marcus Williams", email_address: "marcus.williams@example.edu" },
    { name: "Ella Martinez", email_address: "ella.martinez@example.edu" },
    { name: "Samira Hassan", email_address: "samira.hassan@example.edu" },
    { name: "Owen Gallagher", email_address: "owen.gallagher@example.edu" },
    { name: "Leah Kim", email_address: "leah.kim@example.edu" },
    { name: "Diego Ramirez", email_address: "diego.ramirez@example.edu" }
  ]

  scale_memberships = roster_people.each_with_index.map do |attributes, index|
    user = demo_user.call(attributes)

    organization.memberships.find_or_initialize_by(user: user).tap do |membership|
      membership.role = if index == 0
        :owner
      elsif index.in?([ 6, 18 ])
        :coordinator
      else
        :member
      end
      membership.announcement_emails_enabled = index % 7 != 0
      membership.event_reminder_emails_enabled = index % 5 != 0
      membership.recruitment_emails_enabled = index % 6 != 0
      membership.save!
    end
  end

  pending_invitations = {
    "camille.bennett@example.edu" => :member,
    "riley.nguyen@example.edu" => :officer
  }

  pending_invitations.each do |email_address, role|
    invitation = organization.invitations.unresolved
      .where("lower(email) = ?", email_address)
      .first_or_initialize
    invitation.assign_attributes(
      invited_by: demo_users.fetch("demo-owner@example.test"),
      email: email_address,
      role: role,
      expires_at: 14.days.from_now
    )
    invitation.save!
  end

  # Leave at least one full day to RSVP, even on the eve of a first Friday.
  first_friday = (today + 1).next_occurring(:friday)
  first_friday = first_friday.end_of_month.next_occurring(:friday) if first_friday.day > 7
  film_night = first_friday.in_time_zone.change(hour: 19)
  workshop = (today + 1).next_occurring(:saturday).in_time_zone.change(hour: 15, min: 30)
  editing_lab = (today + 7).next_occurring(:wednesday).in_time_zone.change(hour: 18)

  # Keep the existing screening, its RSVPs and links when upgrading an older demo.
  organization.events.find_by(title: "End-of-Semester Screening")&.update!(title: "Student Shorts Screening")

  event_attributes = {
    "First Friday Film Night" => {
      description: "Bring a favorite short film and something small to share if you can.",
      location: "Student Union screening room",
      starts_at: film_night,
      ends_at: film_night + 2.hours,
      capacity: 24,
      rsvp_deadline: film_night - 25.hours
    },
    "Camera Workshop" => {
      description: "A hands-on afternoon with the club cameras. No previous experience needed.",
      location: "Media lab 204",
      starts_at: workshop,
      ends_at: workshop + 90.minutes,
      capacity: 12,
      rsvp_deadline: workshop - 1.day
    },
    "Wednesday Editing Lab" => {
      description: "Bring a rough cut and headphones. We'll pair up for feedback before the next screening.",
      location: "Media lab 112",
      starts_at: editing_lab,
      ends_at: editing_lab + 2.hours,
      capacity: 16,
      rsvp_deadline: editing_lab - 1.day
    },
    "Short Film Planning Table" => {
      description: "A working session to choose crews and sketch the next short film.",
      location: "Library group room 3",
      starts_at: 8.days.ago.change(hour: 18, min: 0),
      ends_at: 8.days.ago.change(hour: 19, min: 30)
    },
    "Student Shorts Screening" => {
      description: "A screening of student shorts for members, friends, and collaborators.",
      location: "Hale Hall auditorium",
      starts_at: 3.days.ago.change(hour: 19, min: 0),
      ends_at: 3.days.ago.change(hour: 21, min: 30)
    }
  }

  events = event_attributes.to_h do |title, attributes|
    event = organization.events.find_or_initialize_by(title: title)
    event.update!(attributes.merge(created_by: demo_users.fetch("demo-owner@example.test")))
    [ title, event ]
  end

  rsvp_statuses = {
    "Wednesday Editing Lab" => {
      "demo-owner@example.test" => :maybe,
      "maya.member@example.test" => :attending,
      "theo.member@example.test" => :attending,
      "nina.member@example.test" => :attending
    },
    "First Friday Film Night" => {
      "demo-owner@example.test" => :attending,
      "maya.member@example.test" => :attending,
      "theo.member@example.test" => :maybe,
      "nina.member@example.test" => :not_attending
    },
    "Camera Workshop" => {
      "demo-owner@example.test" => :attending,
      "maya.member@example.test" => :maybe,
      "nina.member@example.test" => :attending
    },
    "Short Film Planning Table" => {
      "demo-owner@example.test" => :attending,
      "maya.member@example.test" => :attending,
      "theo.member@example.test" => :attending
    },
    "Student Shorts Screening" => {
      "demo-owner@example.test" => :attending,
      "maya.member@example.test" => :attending,
      "theo.member@example.test" => :maybe,
      "nina.member@example.test" => :attending
    }
  }

  rsvp_statuses.each do |event_title, statuses_by_email|
    statuses_by_email.each do |email_address, status|
      membership = Membership.find_by!(organization: organization, user: demo_users.fetch(email_address))
      events.fetch(event_title).rsvps.find_or_initialize_by(membership: membership).update!(status: status)
    end
  end

  {
    "First Friday Film Night" => %i[attending attending maybe attending attending attending],
    "Camera Workshop" => %i[attending maybe attending attending attending not_attending attending attending],
    "Wednesday Editing Lab" => %i[maybe attending attending not_attending attending],
    "Student Shorts Screening" => %i[attending attending attending maybe attending]
  }.each do |title, statuses|
    statuses.each_with_index do |status, index|
      events.fetch(title).rsvps.find_or_initialize_by(membership: scale_memberships.fetch(index)).update!(status: status)
    end
  end

  planning_event = events.fetch("Short Film Planning Table")
  unless planning_event.check_in_code_digest?
    planning_event.regenerate_check_in_code
  end
  planning_event.update!(
    check_in_opens_at: planning_event.starts_at - 15.minutes,
    check_in_closes_at: planning_event.ends_at + 15.minutes
  )

  attendance_statuses = {
    "demo-owner@example.test" => { status: :present, minutes_after_start: 0, note: "Opened the room and set out the sign-in sheet." },
    "maya.member@example.test" => { status: :present, minutes_after_start: 2 },
    "theo.member@example.test" => { status: :late, minutes_after_start: 14 },
    "nina.member@example.test" => { status: :excused }
  }

  attendance_statuses.each do |email_address, attributes|
    membership = Membership.find_by!(organization: organization, user: demo_users.fetch(email_address))
    record = planning_event.attendance_records.find_or_initialize_by(membership: membership)
    checked_in_at = if attributes[:minutes_after_start]
      planning_event.starts_at + attributes[:minutes_after_start].minutes
    end
    record.update!(
      status: attributes.fetch(:status),
      checked_in_at: checked_in_at,
      marked_by: demo_users.fetch("demo-owner@example.test"),
      note: attributes[:note]
    )
  end

  scale_memberships.each_with_index do |membership, index|
    unless (index % 4) == 3
      rsvp_status = %i[attending maybe not_attending][index % 3]
      planning_event.rsvps.find_or_initialize_by(membership: membership).update!(status: rsvp_status)
    end

    next if (index % 5) == 4

    attendance_status = %i[present late excused absent][index % 4]
    planning_event.attendance_records.find_or_initialize_by(membership: membership).update!(
      status: attendance_status,
      checked_in_at: attendance_status.in?(%i[present late]) ? planning_event.starts_at + index.minutes : nil,
      marked_by: demo_users.fetch("demo-owner@example.test")
    )
  end

  announcement_attributes = {
    "First Friday Film Night details" => {
      body: "Meet in the Student Union screening room on #{film_night.strftime("%A, %B %-d")} at 7 PM. Bring a favorite short film to share.",
      audience: :all_members,
      status: :published,
      pinned: true,
      published_at: 2.days.ago
    },
    "Camera Workshop sign-ups" => {
      body: "Join us in Media lab 204 on #{workshop.strftime("%A, %B %-d")} at 3:30 PM. RSVP so we can set aside a camera for you.",
      audience: :all_members,
      status: :published,
      pinned: false,
      published_at: 1.day.ago
    },
    "Officer planning notes" => {
      body: "Draft the next meeting agenda and confirm who can open the screening room.",
      audience: :officers,
      status: :draft,
      pinned: false
    },
    "Short Film Planning follow-up" => {
      body: "Thanks for helping shape the next short film. Crew notes are ready for anyone who RSVP’d.",
      audience: :event_rsvps,
      target_event: planning_event,
      status: :published,
      pinned: false,
      published_at: 6.hours.ago
    },
    "Checked-in crew notes" => {
      body: "The shot list is ready. Add your initials beside the scenes you can edit before Wednesday Editing Lab.",
      audience: :event_attendees,
      target_event: planning_event,
      status: :published,
      pinned: false,
      published_at: 4.hours.ago
    }
  }

  announcement_attributes.each do |title, attributes|
    announcement = organization.announcements.find_or_initialize_by(title: title)
    author = title == "Camera Workshop sign-ups" ? demo_users.fetch("maya.member@example.test") : demo_users.fetch("demo-owner@example.test")
    announcement.update!(attributes.merge(author: author))
  end

  delivered_announcement = organization.announcements.find_by!(title: "First Friday Film Night details")
  delivered_announcement.recipient_memberships.find_each do |membership|
    delivery = delivered_announcement.announcement_deliveries.find_or_initialize_by(membership: membership)
    if membership.announcement_emails_enabled?
      delivery.update!(
        user: membership.user,
        email: membership.user.email_address,
        status: :sent,
        skipped_reason: nil,
        sent_at: 2.hours.ago
      )
    else
      delivery.update!(
        user: membership.user,
        email: membership.user.email_address,
        status: :skipped,
        skipped_reason: "announcement_emails_disabled",
        sent_at: nil
      )
    end
  end
  delivered_announcement.update!(emailed_at: 2.hours.ago)

  active_join_link = organization.organization_join_links.find_by(label: "Autumn Involvement Fair") ||
    organization.organization_join_links.find_or_initialize_by(label: "Student Involvement Fair")
  active_join_link.update!(
    label: "Student Involvement Fair",
    created_by: demo_users.fetch("demo-owner@example.test"),
    role: :member,
    active: true,
    expires_at: 90.days.from_now,
    max_uses: 100
  )

  expired_join_link = organization.organization_join_links.find_or_initialize_by(label: "General recruitment link — closed")
  expired_join_link.update!(
    created_by: demo_users.fetch("demo-owner@example.test"),
    role: :member,
    active: false,
    expires_at: 1.day.ago,
    max_uses: nil
  )

  if archived_organization.new_record?
    archived_organization.current_semester_label = ApplicationController.helpers.current_semester_label(today - 4.months)
  end
  archived_organization.update!(
    name: "Archived Film Committee",
    description: "A closed demo workspace kept for historical records.",
    contact_email: "archived-film@example.test",
    website_url: "https://archived-film.example.test",
    meeting_note: "Archived after last semester",
    archived_at: 30.days.ago
  )
  archived_membership = archived_organization.memberships.find_or_initialize_by(user: demo_users.fetch("demo-owner@example.test"))
  archived_membership.update!(role: :owner)

  [ organization, archived_organization ].each do |workspace|
    workspace.activity_log_entries.where("metadata @> ?", { demo_seed: true }.to_json).destroy_all
  end

  activity_entries = [
    {
      actor: demo_users.fetch("demo-owner@example.test"),
      action: "settings.updated",
      subject: organization,
      summary: "Avery Thompson updated organization settings.",
      occurred_at: 2.days.ago,
      metadata: { changed_fields: %w[meeting_note current_semester_label] }
    },
    {
      actor: demo_users.fetch("maya.member@example.test"),
      action: "announcement.published",
      subject: organization.announcements.find_by!(title: "Camera Workshop sign-ups"),
      summary: "Maya Patel published Camera Workshop sign-ups.",
      occurred_at: 1.day.ago,
      metadata: { title: "Camera Workshop sign-ups", audience: "all_members" }
    },
    {
      actor: demo_users.fetch("demo-owner@example.test"),
      action: "announcement.emailed",
      subject: delivered_announcement,
      summary: "Avery Thompson emailed First Friday Film Night details.",
      occurred_at: 2.hours.ago,
      metadata: {
        title: delivered_announcement.title,
        sent_count: delivered_announcement.announcement_deliveries.sent.count,
        skipped_count: delivered_announcement.announcement_deliveries.skipped.count
      }
    },
    {
      actor: demo_users.fetch("theo.member@example.test"),
      action: "rsvp.changed",
      subject: events.fetch("First Friday Film Night").rsvps.find_by!(membership: Membership.find_by!(organization: organization, user: demo_users.fetch("theo.member@example.test"))),
      summary: "Theo Brooks RSVP’d maybe for First Friday Film Night.",
      occurred_at: 18.hours.ago,
      metadata: { event_title: "First Friday Film Night", status: "maybe" }
    },
    {
      actor: demo_users.fetch("demo-owner@example.test"),
      action: "attendance.marked",
      subject: planning_event.attendance_records.find_by!(membership: Membership.find_by!(organization: organization, user: demo_users.fetch("nina.member@example.test"))),
      summary: "Avery Thompson marked Nina Alvarez excused for Short Film Planning Table.",
      occurred_at: planning_event.ends_at,
      metadata: { event_title: planning_event.title, member_name: "Nina Alvarez", status: "excused" }
    },
    {
      actor: demo_users.fetch("demo-owner@example.test"),
      action: "check_in.opened",
      subject: planning_event,
      summary: "Avery Thompson opened check-in for Short Film Planning Table.",
      occurred_at: planning_event.check_in_opens_at,
      metadata: { event_title: planning_event.title, duration_minutes: 120 }
    },
    {
      actor: demo_users.fetch("maya.member@example.test"),
      action: "member.role_changed",
      subject: Membership.find_by!(organization: organization, user: demo_users.fetch("theo.member@example.test")),
      summary: "Maya Patel changed Theo Brooks from member to coordinator.",
      occurred_at: 3.days.ago,
      metadata: { from_role: "member", to_role: "coordinator" }
    },
    {
      actor: demo_users.fetch("demo-owner@example.test"),
      action: "recruitment_link.created",
      subject: active_join_link,
      summary: "Avery Thompson created the Student Involvement Fair recruitment link.",
      occurred_at: 4.days.ago,
      metadata: { label: active_join_link.label, role: "member", max_uses: active_join_link.max_uses }
    },
    {
      actor: demo_users.fetch("demo-owner@example.test"),
      action: "report.exported",
      summary: "Avery Thompson exported the participation report.",
      occurred_at: 6.hours.ago,
      metadata: { report: "participation", format: "csv" }
    },
    {
      actor: demo_users.fetch("nina.member@example.test"),
      action: "communication_preferences.updated",
      subject: Membership.find_by!(organization: organization, user: demo_users.fetch("nina.member@example.test")),
      summary: "Nina Alvarez updated their communication preferences.",
      occurred_at: 5.hours.ago,
      metadata: {}
    }
  ]

  activity_entries.each do |attributes|
    ActivityLog.record!(
      organization: organization,
      actor: attributes[:actor],
      action: attributes[:action],
      subject: attributes[:subject],
      summary: attributes[:summary],
      occurred_at: attributes[:occurred_at],
      metadata: attributes.fetch(:metadata).merge(demo_seed: true)
    )
  end

  ActivityLog.record!(
    organization: archived_organization,
    actor: demo_users.fetch("demo-owner@example.test"),
    action: "organization.archived",
    subject: archived_organization,
    summary: "Avery Thompson archived Archived Film Committee.",
    occurred_at: 30.days.ago,
    metadata: { organization_name: archived_organization.name, demo_seed: true }
  )
end

puts "Seeded Buckeye Film Society with a 12-person roster, report-ready attendance records, communication preferences, settings data, log book activity, and recruitment links."
puts "Choose Enter demo workspace on the sign-in page to explore Buckeye Film Society."
