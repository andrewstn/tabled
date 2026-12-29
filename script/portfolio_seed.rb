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

  # Launching an edited workspace is fine. Rebuilding it still requires the
  # complete inventory check in remove_generated!.
  def owner_for(club)
    entry = club.activity_log_entries.find_by(action: "organization.created", subject: club)
    unless entry&.metadata&.key?(MANIFEST) && entry.actor && !entry.actor.demo_account? &&
        club.memberships.owner.exists?(user_id: entry.actor_id)
      raise "Cannot identify the original portfolio owner. Leaving the workspace unchanged."
    end
    entry.actor
  end

  private

  def replace!(remove:, env:, refresh: false)
    without_delivery do
      ApplicationRecord.transaction(requires_new: true) do
        if refresh
          owner = owner_for(Organization.lock.find_by!(slug: SLUG))
          owner_email!(owner.email_address)
          @login = { password_digest: owner.password_digest }
        elsif !remove
          credentials!(env)
        end
        remove_generated!
        populate! unless remove
      end
    end
  rescue ActiveRecord::InvalidForeignKey
    raise "Portfolio records have other dependents. Nothing was changed."
  end

  def credentials!(env)
    owner_email!(env.fetch("PORTFOLIO_OWNER_EMAIL", ""))
    password = env.fetch("PORTFOLIO_OWNER_PASSWORD", "")
    unless self.class.valid_password?(password)
      raise "Set PORTFOLIO_OWNER_PASSWORD to at least 12 characters and at most 72 bytes."
    end
    @login = { password: password }
  end

  def owner_email!(email)
    @email = email.strip.downcase
    unless @email.match?(URI::MailTo::EMAIL_REGEXP) && @email.match?(/@example\.(com|net|org|test)\z/)
      raise "Set PORTFOLIO_OWNER_EMAIL to a reserved address such as andrew.stoneman@example.test."
    end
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
      raise "Unrecognized or changed portfolio records. Refusing to replace or remove this workspace."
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
    @founding_entry.update_columns(metadata: { MANIFEST => inventory(@club).transform_keys(&:table_name) })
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
