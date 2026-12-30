require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  test "calendar terms change at midnight in the Rails time zone" do
    Time.use_zone("Eastern Time (US & Canada)") do
      {
        "2026-12-31 23:59:59" => "Fall 2026",
        "2027-01-01 00:00:00" => "Spring 2027",
        "2027-05-31 23:59:59" => "Spring 2027",
        "2027-06-01 00:00:00" => "Summer 2027",
        "2027-07-31 23:59:59" => "Summer 2027",
        "2027-08-01 00:00:00" => "Fall 2027"
      }.each do |time, label|
        travel_to(Time.zone.parse(time)) { assert_equal label, current_semester_label, time }
      end
    end
  end

  test "an explicit historical date supplies its own term and year" do
    assert_equal "Spring 2024", current_semester_label(Date.new(2024, 5, 31))
  end

  test "formats event dates with the year" do
    time = Time.zone.local(2027, 9, 14, 19, 30)

    assert_equal "Tuesday, September 14, 2027", event_date_label(time)
    assert_equal "Tuesday, September 14, 2027 at 7:30 PM", event_time_label(time)
  end
end
