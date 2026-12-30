require "test_helper"
require "rake"

class DemoRefreshTaskTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks if Rake::Task.tasks.none? { |task| task.name == "demo:refresh" }
    Rake::Task["demo:refresh"].reenable
  end

  test "refresh keeps the public demo workspace current" do
    organizations(:film_society).update!(slug: "fixture-film-society")
    load Rails.root.join("db/seeds/demo.rb")

    stale_event = Organization.find_by!(slug: "buckeye-film-society").events.find_by!(title: "First Friday Film Night")
    stale_event.update!(
      starts_at: 2.years.ago.change(hour: 19, min: 0),
      ends_at: 2.years.ago.change(hour: 21, min: 0),
      rsvp_deadline: 2.years.ago.change(hour: 18, min: 0)
    )

    Rake::Task["demo:refresh"].invoke

    refreshed_event = Organization.find_by!(slug: "buckeye-film-society").events.find_by!(title: "First Friday Film Night")
    assert_operator refreshed_event.starts_at, :>, Time.current
    assert_operator refreshed_event.rsvp_deadline, :>, Time.current
    assert User.find_by!(email_address: "demo-owner@example.test").demo_account?
  end

  test "refresh rolls the schedule and semester forward without duplicating demo records" do
    organizations(:film_society).update!(slug: "fixture-film-society")
    counts = nil
    {
      "2026-12-31" => "Fall 2026",
      "2027-01-01" => "Spring 2027",
      "2027-05-31" => "Spring 2027",
      "2027-06-01" => "Summer 2027",
      "2027-07-31" => "Summer 2027",
      "2027-08-01" => "Fall 2027"
    }.each do |date, label|
      travel_to Time.zone.parse("#{date} 23:30") do
        load Rails.root.join("db/seeds/demo.rb")
        club = Organization.find_by!(slug: "buckeye-film-society")
        assert_equal label, club.current_semester_label
        assert_equal ApplicationController.helpers.current_semester_label, club.current_semester_label
        assert_equal "Fall 2026", Organization.find_by!(slug: "archived-film-committee").current_semester_label
        assert_equal 3, club.events.upcoming.count
        club.events.upcoming.each do |event|
          assert_operator event.rsvp_deadline, :>, Time.current
          assert_includes 3..event.capacity, event.attending_count
        end
        friday = club.events.find_by!(title: "First Friday Film Night")
        assert friday.starts_at.friday?
        assert_operator friday.starts_at.day, :<=, 7
        assert club.events.find_by!(title: "Wednesday Editing Lab").starts_at.wednesday?
        assert_includes club.announcements.find_by!(pinned: true).body, friday.starts_at.strftime("%A, %B %-d")
        assert_equal 1, club.events.past.where(starts_at: 30.days.ago..).where.missing(:attendance_records).count
        assert club.announcements.published.exists?(published_at: 1.day.ago..)
        assert club.activity_log_entries.exists?(occurred_at: 1.day.ago..)
        current_counts = [ Event, Membership, Rsvp, Announcement, ActivityLogEntry ].map(&:count)
        counts ||= current_counts
        assert_equal counts, current_counts
      end
    end
  end

  test "refresh refuses a matching slug owned by a real organization" do
    club = organizations(:film_society)
    original = club.attributes
    error = assert_raises(RuntimeError) { Rake::Task["demo:refresh"].invoke }
    assert_match /isolated demo workspace/, error.message
    assert_equal original, club.reload.attributes
    assert_not User.exists?(demo_account: true)
  end

  test "a reserved roster email cannot convert a real user or leave a partial refresh" do
    organizations(:film_society).update!(slug: "fixture-film-society")
    user = users(:member)
    user.update!(email_address: "diego.ramirez@example.edu")
    original = user.attributes
    error = assert_raises(RuntimeError) { Rake::Task["demo:refresh"].invoke }
    assert_match /reserved email/, error.message
    assert_equal original, user.reload.attributes
    assert_not Organization.exists?(slug: "buckeye-film-society")
    assert_not User.exists?(email_address: "demo-owner@example.test")
  end
end
