require_relative "portfolio_content"

# Used only by the portfolio launcher and tasks. Keep this outside db/seeds so db:seed,
# db:prepare and demo:refresh never select it.
class PortfolioSeed
  include PortfolioContent

  DATABASE = "tabled_portfolio_development"
  SLUG = "buckeye-vinyl-society"
  MANIFEST = "portfolio_seed_v1"

  def self.valid_password?(password)
    password.present? && password.length >= 12 && password.bytesize <= 72
  end

  def run!(remove: false, refresh: false)
    raise "Portfolio tasks require Rails development." unless Rails.env.development?

    ApplicationRecord.connection_pool.with_connection do |connection|
      verify_database!(connection)
      replace!(remove: remove, env: ENV, refresh: refresh)
    end
  end

  # Only the launcher may need an empty database, before its first migration.
  def verify_database!(connection, allow_empty: false)
    unless connection.current_database == DATABASE &&
        connection.raw_connection.host.start_with?("/") &&
        connection.select_value("SELECT inet_server_addr() IS NULL AND current_schema() = 'public'") &&
        ((allow_empty && connection.tables.empty?) ||
          (connection.pool.internal_metadata.table_exists? && connection.pool.internal_metadata[:environment] == "development"))
      raise "Use the dedicated #{DATABASE} development database over a local PostgreSQL Unix socket."
    end
  end

  # The sign-in account was the first generated user. Its original ID remains
  # in the creation record even if it changes roles or leaves the club.
  def founder_for(club)
    entry = club&.activity_log_entries&.find_by(action: "organization.created", subject: club)
    ids = entry.metadata[MANIFEST] if entry&.metadata.is_a?(Hash)
    unless club&.slug == SLUG && ids.is_a?(Hash) && ids["organizations"] == [ club.id ] &&
        ids["activity_log_entries"].is_a?(Array) && ids["activity_log_entries"].include?(entry.id) &&
        ids["users"].is_a?(Array) && ids["users"].first == entry.actor_id && entry.actor && !entry.actor.demo_account?
      raise "Cannot verify the portfolio creation record and original sign-in. Check the local database or restore a known portfolio backup."
    end
    unless club.memberships.owner.joins(:user).exists?(users: { demo_account: false })
      raise "The portfolio has no valid owner. Check the ownership records before trying again."
    end
    entry.actor
  end

  def owner_for(club)
    founder = founder_for(club)
    unless club.memberships.owner.exists?(user: founder)
      raise "The original sign-in is no longer an owner. Use bin/portfolio to reopen or bin/portfolio reset to back up and start fresh."
    end
    founder
  end

  # The caller must preserve the verified database and supply a freshly
  # migrated one. Never run the in-place removal path during a reset.
  def reset!
    raise "Portfolio tasks require Rails development." unless Rails.env.development?

    pool = ApplicationRecord.connection_pool
    oid = pool.with_connection do |connection|
      verify_database!(connection)
      use_login!(founder_for(Organization.find_by(slug: SLUG)))
      connection.select_value("SELECT oid FROM pg_database WHERE datname = current_database()")
    end
    pool.disconnect!
    yield oid

    pool.with_connection do |connection|
      verify_database!(connection)
      without_delivery do
        ApplicationRecord.transaction do
          if Organization.exists? || User.exists?
            raise "The replacement database is not empty. Refusing to overwrite it."
          end
          populate!
        end
      end
    end
  end

  private

  def replace!(remove:, env:, refresh: false)
    without_delivery do
      ApplicationRecord.transaction(requires_new: true) do
        if refresh
          use_login!(owner_for(Organization.lock.find_by(slug: SLUG)))
        elsif !remove
          credentials!(env)
        end
        remove_generated!
        populate! unless remove
      end
    end
  rescue ActiveRecord::InvalidForeignKey
    raise "Portfolio records have other dependents. Nothing was changed. Reopen with bin/portfolio or preserve the database with bin/portfolio reset."
  end

  def use_login!(account)
    @email = account.email_address
    unless reserved_email?(@email)
      raise "Sign in with bin/portfolio and change the original account to a reserved address such as andrew.stoneman@example.test before rebuilding."
    end
    @login = { password_digest: account.password_digest }
  end

  def credentials!(env)
    @email = env.fetch("PORTFOLIO_OWNER_EMAIL", "").strip.downcase
    unless reserved_email?(@email)
      raise "Set PORTFOLIO_OWNER_EMAIL to a reserved address such as andrew.stoneman@example.test."
    end
    password = env.fetch("PORTFOLIO_OWNER_PASSWORD", "")
    unless self.class.valid_password?(password)
      raise "Set PORTFOLIO_OWNER_PASSWORD to at least 12 characters and at most 72 bytes."
    end
    @login = { password: password }
  end

  def reserved_email?(email)
    email.match?(URI::MailTo::EMAIL_REGEXP) && email.match?(/@example\.(com|net|org|test)\z/)
  end

  # The seed uses model writes only. Keep even future callback deliveries local
  # to this process, and restore the adapters for other tasks in the same run.
  def without_delivery
    mail = ActionMailer::Base.perform_deliveries
    queue = ActiveJob::Base.queue_adapter
    ActionMailer::Base.perform_deliveries = false
    ActiveJob::Base.queue_adapter = :test
    yield
  ensure
    ActiveJob::Base.queue_adapter = queue
    ActionMailer::Base.perform_deliveries = mail
  end

  # Record the exact row IDs in the creation entry's private metadata. Never
  # infer ownership from a matching slug, email domain or name. Delete children
  # first, without dependent callbacks, so PostgreSQL rejects outside references.
  def inventory(club)
    [ club.activity_log_entries, club.announcements, club.attendance_records,
      club.rsvps, club.events, club.invitations, club.organization_join_links,
      club.memberships, club.users, Organization.where(id: club.id) ].to_h do |scope|
      [ scope.klass, scope.reorder(:id).pluck(:id) ]
    end
  end

  def remove_generated!
    club = Organization.lock.find_by(slug: SLUG)
    return unless club

    marker = club.activity_log_entries.find_by(action: "organization.created", subject: club)
    ids = inventory(club)
    unless marker && marker.metadata[MANIFEST] == ids.transform_keys(&:table_name)
      raise "Unrecognized or changed portfolio records. Nothing was removed. Use bin/portfolio to reopen, or bin/portfolio reset to back up a verified workspace and start fresh."
    end

    ids.each do |model, row_ids|
      model.where(id: row_ids).delete_all
    end
  end

  def populate!
    @today = Date.current
    @random = Random.new(1870)
    @club = create_at(Organization, at(-125, 17, 12),
      name: "Buckeye Vinyl Society", slug: SLUG, contact_email: "buckeyevinyl@example.org",
      description: "We’re a group of Ohio State students who take turns playing records and talking about them. " \
        "Most of us started coming before we owned a turntable. We keep a crate of loaners in the Union.",
      meeting_note: "Ohio State University · Listening nights at the Ohio Union",
      current_semester_label: ApplicationController.helpers.current_semester_label(@today))

    roster!
    gatherings!
    bulletin!
    invitations!
    @founding_entry.update_columns(metadata: {
      MANIFEST => inventory(@club).transform_keys(&:table_name),
      "seeded_semester_label" => @club.current_semester_label
    })
  end

  def at(offset, hour, minute = 0)
    (@today + offset).in_time_zone.change(hour: hour, min: minute)
  end

  def create_at(model, time, **attributes)
    model.create!(created_at: time, updated_at: time, **attributes)
  end

  def log(time, actor, action, subject, text)
    create_at(ActivityLogEntry, time, organization: @club, actor: actor, action: action,
      subject: subject, summary: "#{actor.name} #{text}", occurred_at: time)
  end
end
