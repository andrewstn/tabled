require "test_helper"
require "rake"
require_relative "../../../script/portfolio_seed"

class PortfolioSeedTest < ActiveSupport::TestCase
  setup do
    @credentials = { "PORTFOLIO_OWNER_EMAIL" => "andrew.stoneman@example.test", "PORTFOLIO_OWNER_PASSWORD" => SecureRandom.hex(16) }
  end

  test "both tasks refuse Rails test and the ordinary database is ineligible" do
    Rails.application.load_tasks unless Rake::Task.task_defined?("seed:portfolio")
    %w[seed:portfolio seed:portfolio:remove].each do |name|
      task = Rake::Task[name]
      task.reenable
      assert_match(/require Rails development/, assert_raises(RuntimeError) { task.invoke }.message)
    end
    ApplicationRecord.connection_pool.with_connection do |connection|
      error = assert_raises(RuntimeError) { PortfolioSeed.new.verify_database!(connection) }
      assert_match(/tabled_portfolio_development/, error.message)
      assert_raises(RuntimeError) { PortfolioSeed.new.verify_database!(connection, allow_empty: true) }
    end
  end

  test "launcher refresh preserves the original sign-in without reading credentials" do
    seed
    original = club
    owner = PortfolioSeed.new.owner_for(original)
    original.update!(meeting_note: "My local edit")
    original_digest = owner.password_digest

    PortfolioSeed.new.send(:replace!, remove: false, refresh: true, env: {})

    assert_not_equal original.id, club.id
    assert_not_equal original.meeting_note, club.meeting_note
    replacement = PortfolioSeed.new.owner_for(club)
    assert_equal owner.email_address, replacement.email_address
    assert_equal original_digest, replacement.password_digest
    assert replacement.authenticate(@credentials.fetch("PORTFOLIO_OWNER_PASSWORD"))
    assert_not replacement.demo_account?
  end

  test "reopening after a transfer or departure keeps the original login without changing permissions" do
    seed
    workspace = club
    original = workspace.memberships.owner.sole
    founder = original.user
    successor = workspace.memberships.officer.first
    assert OwnershipTransfer.new(organization: workspace, target_membership_id: successor.id).transfer
    assert MembershipRoleUpdater.new(membership: original, role: :member).update

    launcher = PortfolioSeed.new
    assert_equal founder, launcher.founder_for(workspace)
    assert_not OrganizationPolicy.new(founder, workspace).manage?
    # A role-only change leaves the record IDs intact. Refresh must still fail.
    error = assert_raises(RuntimeError) { launcher.send(:replace!, remove: false, refresh: true, env: {}) }
    assert_includes error.message, "bin/portfolio reset"
    assert original.reload.member?

    assert MembershipRemover.new(membership: original).remove
    assert_equal founder, launcher.founder_for(workspace)
    assert_not OrganizationPolicy.new(founder, workspace).show?
    assert_raises(RuntimeError) { launcher.send(:replace!, remove: false, refresh: true, env: {}) }
    assert_equal successor, workspace.memberships.owner.sole
    assert_not workspace.memberships.exists?(user: founder)
  end

  test "reopening rejects invalid ownership, demo accounts and mismatched creation records" do
    seed
    workspace = club
    launcher = PortfolioSeed.new
    original = workspace.memberships.owner.sole
    entry = workspace.activity_log_entries.find_by!(action: "organization.created")
    original.update!(role: :member)
    assert_raises(RuntimeError) { launcher.founder_for(workspace) }
    original.update!(role: :owner)
    original.user.update!(demo_account: true)
    assert_raises(RuntimeError) { launcher.founder_for(workspace) }
    original.user.update!(demo_account: false)
    entry.update!(actor: workspace.memberships.officer.first.user)
    assert_raises(RuntimeError) { launcher.founder_for(workspace) }
    entry.update!(actor: original.user, metadata: { PortfolioSeed::MANIFEST => {} })
    assert_raises(RuntimeError) { launcher.founder_for(workspace) }
    assert_raises(RuntimeError) { launcher.founder_for(nil) }
  end

  test "reset cannot begin a backup in the Rails test environment" do
    error = assert_raises(RuntimeError) { PortfolioSeed.new.reset! { flunk "unexpected backup" } }
    assert_match(/Rails development/, error.message)
  end

  test "credentials must be local, reserved and usable by normal authentication" do
    [ {}, { "PORTFOLIO_OWNER_EMAIL" => "andrew@osu.edu" }, { "PORTFOLIO_OWNER_PASSWORD" => "short" },
      { "PORTFOLIO_OWNER_PASSWORD" => " " * 20 }, { "PORTFOLIO_OWNER_PASSWORD" => "x" * 73 } ].each do |changes|
      assert_raises(RuntimeError) { seed(changes.empty? ? {} : @credentials.merge(changes)) }
    end
    assert_nil club
  end

  test "editable owner, full roster, recruitment and participation without deliveries" do
    mail = ActionMailer::Base.perform_deliveries
    queue = ActiveJob::Base.queue_adapter
    notifications = []
    watch = ->(name, *) { notifications << name }
    ActiveSupport::Notifications.subscribed(watch, /deliver\.action_mailer|enqueue.*\.active_job/) { seed }
    assert_empty notifications
    assert_same queue, ActiveJob::Base.queue_adapter
    assert_equal mail, ActionMailer::Base.perform_deliveries
    assert_empty AnnouncementDelivery.where(announcement: club.announcements)

    owner = User.authenticate_by(email_address: @credentials.fetch("PORTFOLIO_OWNER_EMAIL"), password: @credentials.fetch("PORTFOLIO_OWNER_PASSWORD"))
    assert_equal "Andrew Stoneman", owner.name
    assert_equal owner, club.memberships.owner.sole.user
    assert OrganizationPolicy.new(owner, club).transfer_ownership?
    assert AnnouncementPolicy.new(owner, club).create?
    assert_not club.users.exists?(demo_account: true)
    assert_equal({ "owner" => 1, "officer" => 3, "coordinator" => 2, "member" => 28 }, club.memberships.group(:role).count)
    assert club.users.pluck(:email_address).all? { |email| email.match?(/@example\.(org|test)\z/) }
    assert_not club.memberships.exists?(announcement_emails_enabled: true)
    assert_equal 6, club.announcements.published_for(club.memberships.owner.sole).count
    assert_equal 1, club.announcements.where(pinned: true).count
    assert_equal 5, club.activity_log_entries.where(action: "member.role_changed").count
    assert_equal 33, club.organization_join_links.sum(:uses_count)
    report = SemesterReport.new(organization: club)
    assert_equal 3, report.upcoming_events
    assert_equal 9, report.events_held
    assert_equal 8, report.events_with_attendance_recorded
    assert_equal 3, report.pending_invitations
    assert_equal 2, report.active_recruitment_links
    assert_equal AttendanceRecord::STATUSES.sort, report.attendance_status_counts.keys.sort
    assert_operator report.member_participation.map(&:attendance_rate).uniq.size, :>=, 5
    assert_equal [ 23, 13, 9 ], club.events.upcoming.map(&:attending_count)
    assert_equal 1, club.events.past.where(starts_at: 30.days.ago..).where.missing(:attendance_records).count
  end

  test "refresh across a winter break and semester boundary keeps a consistent history" do
    [ "2026-12-18 23:59", "2027-01-03 00:01", "2027-08-01 12:00" ].each do |date|
      travel_to Time.zone.parse(date) do
        seed
        workspace = club
        assert_equal ApplicationController.helpers.current_semester_label, workspace.current_semester_label
        assert_equal 34, workspace.memberships.count
        assert_equal 12, workspace.events.count
        assert_equal 6, workspace.announcements.published.count
        assert_equal 3, workspace.events.upcoming.where(rsvp_deadline: Time.current..).count
        assert_equal 8, workspace.events.past.joins(:attendance_records).distinct.count
        assert_includes workspace.announcements.find_by!(pinned: true).body, workspace.events.upcoming.first.starts_at.strftime("%A, %B %-d")
        assert_not workspace.activity_log_entries.where("occurred_at > ? OR occurred_at != created_at", Time.current).exists?
        assert_not workspace.announcements.where("published_at > ? OR published_at < created_at", Time.current).exists?
        assert_not workspace.rsvps.joins(:membership).where(<<~SQL).exists?
          rsvps.created_at < memberships.created_at OR rsvps.created_at < events.created_at
          OR rsvps.created_at > events.rsvp_deadline
        SQL
        assert_not workspace.attendance_records.joins(:membership).where(<<~SQL).exists?
          attendance_records.created_at < memberships.created_at OR attendance_records.created_at < events.starts_at
          OR checked_in_at NOT BETWEEN events.starts_at AND events.ends_at
          OR (status IN ('present', 'late')) != (checked_in_at IS NOT NULL)
        SQL
      end
    end
  end

  test "a matching slug or email never grants ownership and a failed refresh rolls back" do
    original = organizations(:film_society)
    original.update!(slug: PortfolioSeed::SLUG)
    assert_raises(RuntimeError) { PortfolioSeed.new.owner_for(original) }
    assert_raises(RuntimeError) { seed }
    assert_raises(RuntimeError) { remove }
    assert_equal original, club
    original.update!(slug: "film-society")
    seed
    owner = club.memberships.owner.sole.user
    other = users(:member)
    other.update!(email_address: "other@example.net")
    assert_raises(RuntimeError) { seed(@credentials.merge("PORTFOLIO_OWNER_EMAIL" => other.email_address)) }
    assert_equal owner, club.memberships.owner.sole.user
    assert_equal other.attributes, other.reload.attributes
    assert_equal 34, club.memberships.count
  end

  test "cleanup preserves unrelated accounts and refuses extra records or shared users" do
    counts = [ Organization, User, Membership, ActivityLogEntry ].to_h { |model| [ model, model.count ] }
    seed
    extra = club.invitations.create!(invited_by: club.memberships.owner.sole.user, email: "extra@example.net", role: :member)
    assert_equal club.memberships.owner.sole.user, PortfolioSeed.new.owner_for(club)
    assert_raises(RuntimeError) { PortfolioSeed.new.send(:replace!, remove: false, refresh: true, env: {}) }
    assert_raises(RuntimeError) { remove }
    assert_raises(RuntimeError) { seed }
    assert Invitation.exists?(extra.id)
    extra.destroy!
    outside = organizations(:film_society).memberships.create!(user: club.memberships.owner.sole.user, role: :member)
    assert_raises(RuntimeError) { remove }
    assert_equal 34, club.memberships.count
    outside.destroy!
    remove
    remove
    assert_nil club
    counts.each { |model, count| assert_equal count, model.count }
  end

  private

  def club
    Organization.find_by(slug: PortfolioSeed::SLUG)
  end

  # Exercise the transactional writer inside Rails' rolled-back test fixtures.
  # The public entry point always checks the real environment and database.
  def seed(env = @credentials)
    PortfolioSeed.new.send(:replace!, remove: false, env: env)
  end

  def remove
    PortfolioSeed.new.send(:replace!, remove: true, env: {})
  end
end
