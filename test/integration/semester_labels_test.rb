require "test_helper"
require_relative "../../script/portfolio_seed"

class SemesterLabelsTest < ActionDispatch::IntegrationTest
  test "sign-in and registration roll into the new year on the next request" do
    [ new_session_path, new_user_path ].each do |path|
      travel_to Time.zone.local(2026, 12, 31, 23, 59, 59) do
        get path
        assert_select ".masthead .term", text: /Fall 2026/
        assert_select "meta[name=turbo-cache-control][content=no-cache]"
      end
      travel_to Time.zone.local(2027, 1, 1) do
        get path, headers: { "If-None-Match" => response.headers.fetch("ETag") }
        assert_response :success
        assert_select ".masthead .term", text: /Spring 2027/
      end
    end
  end

  test "an ordinary dashboard with no override rolls over without a settings change" do
    club = organizations(:film_society)
    post session_path, params: { email_address: users(:owner).email_address, password: "password1234" }
    travel_to Time.zone.local(2026, 12, 31, 23, 59, 59) do
      get organization_path(club)
      assert_select ".club-details dd", text: "Fall 2026"
      assert_select "meta[name=turbo-cache-control][content=no-cache]"
    end

    travel_to Time.zone.local(2027, 1, 1) do
      get organization_path(club), headers: { "If-None-Match" => response.headers.fetch("ETag") }
      assert_response :success
      assert_select ".folders .term", text: /Spring 2027/
      assert_select ".club-details dd", text: "Spring 2027"
      assert_nil club.reload.current_semester_label

      club.archive!
      get organization_path(club)
      assert_select ".club-details dt", text: "Current semester", count: 0
    end
  end

  test "folders and the index follow the calendar while the dashboard keeps a manual term" do
    club = organizations(:film_society)
    club.update!(current_semester_label: "Fall 2026")
    post session_path, params: { email_address: users(:owner).email_address, password: "password1234" }

    travel_to Time.zone.local(2027, 5, 31) do
      get root_path
      assert_select ".folders .term", text: /Spring 2027/
      assert_select ".document-meta span", text: "Spring 2027"
      assert_select "meta[name=turbo-cache-control][content=no-cache]"
    end
    travel_to Time.zone.local(2027, 6, 1) do
      get organization_path(club)
      assert_select ".folders .term", text: /Summer 2027/
      assert_select ".club-details dd", text: "Fall 2026"
      get edit_organization_path(club)
      assert_select "#organization_current_semester_label[value=?][placeholder=?]", "Fall 2026", "Summer 2027"
    end
  end

  test "the demo follows the calendar between refreshes without rewriting its archive or snapshot" do
    organizations(:film_society).update!(slug: "fixture-film-society")
    travel_to Time.zone.local(2027, 7, 31) do
      load Rails.root.join("db/seeds/demo.rb")
      post demo_session_path
      follow_redirect!
      assert_select ".folders .term", text: /Summer 2027/
      assert_select ".club-details dd", text: "Summer 2027"
    end

    club = Organization.find_by!(slug: "buckeye-film-society")
    archive = Organization.find_by!(slug: "archived-film-committee")
    travel_to Time.zone.local(2027, 8, 1) do
      get organization_path(club)
      assert_select ".folders .term", text: /Fall 2027/
      assert_select ".club-details dd", text: "Fall 2027"
      get edit_organization_path(club)
      assert_select "#organization_current_semester_label[value=?]", "Fall 2027"
      assert_equal "Summer 2027", club.reload.current_semester_label

      get organization_path(archive)
      assert_select ".club-details dd", text: "Spring 2027"
    end
  end

  test "the editable portfolio rolls over until its owner supplies a label" do
    club = travel_to(Time.zone.local(2027, 5, 31)) { sign_in_to_portfolio }
    travel_to Time.zone.local(2027, 6, 1) do
      get organization_path(club)
      assert_select ".club-details dd", text: "Summer 2027"
      assert_equal "Spring 2027", club.reload.current_semester_label
      get edit_organization_path(club)
      field = css_select("#organization_current_semester_label").first
      assert_equal "Summer 2027", field["placeholder"]
      assert_empty field["value"].to_s
      patch organization_path(club), params: { organization: { meeting_note: "Union", current_semester_label: field["value"].to_s } }
      assert_redirected_to organization_path(club)
    end

    travel_to Time.zone.local(2027, 8, 1) do
      get organization_path(club)
      assert_select ".club-details dd", text: "Fall 2027"
      patch organization_path(club), params: { organization: { current_semester_label: "Spring 2027" } }
      follow_redirect!
      assert_select ".club-details dd", text: "Spring 2027"
    end
  end

  test "an untouched legacy portfolio rolls over while an edited label is preserved" do
    club = travel_to(Time.zone.local(2026, 12, 31)) { sign_in_to_portfolio }
    creation = club.activity_log_entries.find_by!(action: "organization.created")
    creation.update!(metadata: creation.metadata.except("seeded_semester_label"))
    travel_to Time.zone.local(2027, 1, 1) do
      get organization_path(club)
      assert_select ".club-details dd", text: "Spring 2027"
      club.update!(current_semester_label: "Winter session")
      get organization_path(club)
      assert_select ".club-details dd", text: "Winter session"
    end
  end

  private

  def sign_in_to_portfolio
    email = "andrew.stoneman@example.test"
    password = SecureRandom.hex(16)
    credentials = { "PORTFOLIO_OWNER_EMAIL" => email, "PORTFOLIO_OWNER_PASSWORD" => password }
    PortfolioSeed.new.send(:replace!, remove: false, env: credentials)
    post session_path, params: { email_address: email, password: password }
    Organization.find_by!(slug: PortfolioSeed::SLUG)
  end
end
