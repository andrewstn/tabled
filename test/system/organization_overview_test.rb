require "application_system_test_case"

class OrganizationOverviewTest < ApplicationSystemTestCase
  setup do
    @club = organizations(:film_society)
    visit new_session_path
    fill_in "Member email", with: users(:owner).email_address
    fill_in "Password", with: "password1234"
    click_on "Sign in"
    assert_text "Signed in as Alex Morgan"
  end

  test "changing the pin height leaves the empty schedule and roster in place" do
    events(:upcoming_film_night).destroy!
    visit organization_path(@club)
    assert_text "No upcoming gatherings."
    roster_top = top_of(".register")
    notice_height = find(".bulletin").native.size.height

    announcements(:pinned_all_members).update!(body: "Bring your favorite short film to the screening. " * 20)
    refresh
    assert_operator find(".bulletin").native.size.height, :>, notice_height
    assert_in_delta roster_top, top_of(".register"), 1
    gap = top_of(".register") - find(".empty-record").evaluate_script("this.getBoundingClientRect().bottom")
    assert_in_delta 24, gap, 4
  end

  test "keyboard jump focuses the pinned notice then its title" do
    visit organization_announcements_path(@club)
    find_link("Jump to pinned notice ↓").send_keys(:enter)
    assert_selector "#published-bulletin .pinned:focus"
    find(".pinned").send_keys(:tab)
    assert_selector ".pinned a:focus", text: announcements(:pinned_all_members).title
  end

  test "phone tab order follows the active task, next gathering, bulletin and later dates" do
    @club.events.create!(created_by: users(:owner), title: "Unmarked screening", starts_at: 1.day.ago)
    @club.events.create!(created_by: users(:owner), title: "Later workshop", starts_at: 1.week.from_now)
    original_size = page.current_window.size
    page.current_window.resize_to(390, 844)
    visit organization_path(@club)

    find(".section-nav a:last-of-type").send_keys(:tab)
    [ ".attention a", ".gatherings .record-link", ".event-row a", ".bulletin .record-link",
      ".bulletin h3 a", ".event-row a", ".register .record-link" ].each do |selector|
      find("#{selector}:focus").send_keys(:tab)
    end
  ensure
    page.current_window.resize_to(*original_size) if original_size
  end

  private

  def top_of(selector)
    find(selector).evaluate_script("this.getBoundingClientRect().top")
  end
end
