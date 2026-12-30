# Use a separate maintenance connection so PostgreSQL can rename the original
# database after Rails has verified it and released its own connections.
class PortfolioDatabase
  NAME = PortfolioSeed::DATABASE

  def self.open
    unless ENV["RAILS_ENV"] == "development" && ENV["PGHOST"]&.start_with?("/") &&
        !ENV["PGHOST"].include?(",") && !ENV["PGHOSTADDR"] && !ENV["PGSERVICE"]
      raise "Run bin/portfolio in a local development terminal with PostgreSQL running."
    end
    PG.connect(dbname: "postgres", host: ENV.fetch("PGHOST"), port: ENV.fetch("PGPORT"), connect_timeout: 3) do |pg|
      unless pg.host.start_with?("/") && pg.exec("SELECT inet_server_addr() IS NULL").getvalue(0, 0) == "t"
        raise "Expected a local PostgreSQL socket."
      end
      # The session lock covers verification, creation and seeding across launches.
      unless pg.exec_params("SELECT pg_try_advisory_lock(hashtext($1))", [ NAME ]).getvalue(0, 0) == "t"
        raise "Another portfolio launch is in progress. Wait for it to finish and try again."
      end
      database = new(pg)
      begin
        yield database
      rescue StandardError, Interrupt
        if database.backup_name
          warn "Reset stopped after backup. Your original data is safe in #{database.backup_name}. Check the error below before retrying."
        end
        raise
      end
    end
  end

  attr_reader :backup_name

  def initialize(pg)
    @pg = pg
  end

  def prepare!(reset:)
    return if database(NAME)
    raise "No portfolio database to preserve. Run bin/portfolio for first setup." if reset

    create!
  end

  def backup_and_create!(oid)
    backup = "#{NAME}_backup_#{Time.now.utc.strftime('%Y%m%d_%H%M%S_%6N')}"
    @pg.transaction do
      current = database(NAME)
      unless current && current["oid"] == oid.to_s && current["owned"] == "t"
        raise "Reset requires the verified database and its local PostgreSQL owner. Check your socket and database role."
      end
      raise "Backup #{backup} already exists. Retry bin/portfolio reset." if database(backup)

      @pg.exec("ALTER DATABASE #{@pg.quote_ident(NAME)} RENAME TO #{@pg.quote_ident(backup)}")
      # Roll back the rename if the name changed hands after verification.
      unless database(backup)&.fetch("oid") == oid.to_s
        raise "The database changed during reset. Rename cancelled. Check local PostgreSQL before retrying."
      end
    end

    @backup_name = backup
    puts "Preserved the original portfolio database as #{backup}."
    create!
  rescue PG::ObjectInUse
    raise "Close other connections to #{NAME} (including Rails consoles and database viewers), then retry bin/portfolio reset."
  end

  private

  def database(name)
    @pg.exec_params("SELECT oid, pg_get_userbyid(datdba) = current_user AS owned FROM pg_database WHERE datname = $1", [ name ]).first
  end

  def create!
    puts "Creating #{NAME}…"
    @pg.exec("CREATE DATABASE #{@pg.quote_ident(NAME)} TEMPLATE template0")
  end
end
