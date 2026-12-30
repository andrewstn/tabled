require "test_helper"
require_relative "../../../script/portfolio_seed"
require_relative "../../../script/portfolio_database"

class PortfolioDatabaseTest < ActiveSupport::TestCase
  # Keep database-level DDL completely off the Rails test server. Record the
  # maintenance statements and supply the catalog rows PostgreSQL would see.
  class MaintenanceConnection
    attr_reader :statements
    attr_accessor :busy, :deny_create

    def initialize(*rows)
      @rows = rows
      @statements = []
    end

    def transaction
      @statements << "BEGIN"
      yield
      @statements << "COMMIT"
    rescue StandardError
      @statements << "ROLLBACK"
      raise
    end

    def exec_params(_sql, _params)
      [ @rows.shift ].compact
    end

    def quote_ident(name)
      PG::Connection.quote_ident(name)
    end

    def exec(sql)
      @statements << sql
      raise PG::ObjectInUse if busy && sql.start_with?("ALTER")
      raise PG::InsufficientPrivilege if deny_create && sql.start_with?("CREATE")
    end
  end

  ORIGINAL = { "oid" => "41", "owned" => "t" }.freeze

  test "maintenance refuses non-development before opening a connection" do
    assert_raises(RuntimeError) { PortfolioDatabase.open { flunk "unexpected maintenance connection" } }
  end

  test "reset commits a timestamped rename of the verified database before creating its replacement" do
    pg = MaintenanceConnection.new(ORIGINAL, nil, ORIGINAL)
    database = PortfolioDatabase.new(pg)
    capture_io { database.backup_and_create!(41) }
    assert_match(/\Atabled_portfolio_development_backup_\d{8}_\d{6}_\d{6}\z/, database.backup_name)
    assert_equal [
      "BEGIN",
      %(ALTER DATABASE "tabled_portfolio_development" RENAME TO "#{database.backup_name}"),
      "COMMIT",
      'CREATE DATABASE "tabled_portfolio_development" TEMPLATE template0'
    ], pg.statements
  end

  test "reset refuses missing, foreign, changed or colliding databases without creating anything" do
    missing = MaintenanceConnection.new(nil)
    assert_raises(RuntimeError) { PortfolioDatabase.new(missing).prepare!(reset: true) }
    assert_empty missing.statements

    [ [ ORIGINAL.merge("owned" => "f") ], [ ORIGINAL.merge("oid" => "99") ], [ ORIGINAL, ORIGINAL ] ].each do |rows|
      pg = MaintenanceConnection.new(*rows)
      assert_raises(RuntimeError) { PortfolioDatabase.new(pg).backup_and_create!(41) }
      assert_equal %w[BEGIN ROLLBACK], pg.statements
    end
  end

  test "a busy database or unexpected identity after rename rolls back and never creates a replacement" do
    pg = MaintenanceConnection.new(ORIGINAL, nil)
    pg.busy = true
    error = assert_raises(RuntimeError) { PortfolioDatabase.new(pg).backup_and_create!(41) }
    assert_includes error.message, "Close other connections"
    assert_equal "ROLLBACK", pg.statements.last

    pg = MaintenanceConnection.new(ORIGINAL, nil, ORIGINAL.merge("oid" => "99"))
    assert_raises(RuntimeError) { PortfolioDatabase.new(pg).backup_and_create!(41) }
    assert_equal "ROLLBACK", pg.statements.last
    assert_not pg.statements.any? { |sql| sql.start_with?("CREATE") }
  end

  test "creation failure leaves the committed backup available for recovery" do
    pg = MaintenanceConnection.new(ORIGINAL, nil, ORIGINAL)
    pg.deny_create = true
    database = PortfolioDatabase.new(pg)
    output, = capture_io { assert_raises(PG::InsufficientPrivilege) { database.backup_and_create!(41) } }
    assert_includes output, database.backup_name
    assert_equal "COMMIT", pg.statements[-2]
    assert_match(/\ACREATE DATABASE/, pg.statements.last)
  end
end
