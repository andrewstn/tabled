require "test_helper"

class PublicDemoModeTest < ActionDispatch::IntegrationTest
  setup do
    users(:owner).update!(demo_account: true)
    post demo_session_path
  end

  test "demo account can browse organization workspace" do
    get organization_path(organizations(:film_society))

    assert_response :success
    assert_select "strong", text: "Public demo mode:"
    assert_select "h1", text: organizations(:film_society).name
  end

  test "demo visitors can read announcements but cannot post, edit or remove them" do
    organization = organizations(:film_society)
    announcement = announcements(:pinned_all_members)
    path = organization_announcement_path(organization, announcement)

    get organization_announcements_path(organization)
    assert_response :success
    assert_select "a", text: "Post announcement", count: 0

    get path
    assert_response :success
    assert_select "h1", text: announcement.title
    assert_select "a", text: "Edit announcement", count: 0
    assert_select "button", text: "Remove announcement", count: 0

    assert_no_difference("Announcement.count") do
      delete path, headers: { "HTTP_REFERER" => path }
    end
    assert_response :see_other
    assert_redirected_to path
    assert_match(/read-only/, flash[:alert])
  end

  test "demo report downloads leave the activity log unchanged" do
    assert_no_difference("ActivityLogEntry.count") do
      get roster_organization_reports_path(organizations(:film_society), format: :csv)
    end

    assert_response :success
    assert_equal "text/csv", response.media_type
  end

  test "demo account cannot update account settings" do
    patch account_settings_path, params: {
      user: {
        name: "Changed Demo User",
        email_address: users(:owner).email_address,
        current_password: "password1234"
      }
    }

    assert_redirected_to root_path
    assert_equal "Alex Morgan", users(:owner).reload.name
    assert_equal "Public demo mode keeps this workspace read-only so it stays intact for everyone.", flash[:alert]
  end

  test "demo account cannot create organization records" do
    assert_no_difference("Organization.count") do
      post organizations_path, params: {
        organization: {
          name: "Vandal Club",
          description: "This should not be created."
        }
      }
    end

    assert_redirected_to root_path
  end

  test "demo account can sign out" do
    delete session_path

    assert_redirected_to new_session_path
  end

  test "non demo account can still mutate in public demo mode" do
    users(:owner).update!(demo_account: false)

    assert_difference("Organization.count", 1) do
      post organizations_path, params: {
        organization: {
          name: "Campus Debate Society",
          description: "A normal signed-in user can still use the app."
        }
      }
    end
  end
end
