require "application_system_test_case"

class AuthenticationSystemTest < ApplicationSystemTestCase
  test "a visitor opens the demo workspace in one click" do
    users(:owner).update!(demo_account: true)
    visit new_session_path

    click_button "Enter demo workspace"

    assert_current_path organization_path(organizations(:film_society))
    assert_selector "h1", text: "Buckeye Film Society"

    click_link "Member roster"
    assert_button "Filter roster", disabled: false
    assert_button "Update", disabled: true
    assert_button "Sign out", disabled: false
    click_link "Invite member"
    assert_field "Email address", disabled: false
    assert_button "Send invitation", disabled: true
  end

  test "a member signs in and opens their organizations" do
    visit new_session_path

    fill_in "Member email", with: users(:owner).email_address
    fill_in "Password", with: "password1234"
    click_on "Sign in"

    assert_text "Signed in as Alex Morgan"
    assert_selector "h1", text: "Your organizations"
  end
end
