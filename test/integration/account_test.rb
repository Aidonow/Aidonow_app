require "test_helper"

# My account (name, email, password) and the picture picker
class AccountTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @lea = User.create!(username: "Lea", email: "lea@test.io", password: "secret123")
    sign_in @lea
  end

  def update_account(**attrs)
    put user_registration_path, params: { user: { username: @lea.username, email: @lea.email, **attrs } }
  end

  test "the navbar menu: My account and My profile, no email" do
    get root_path
    assert_equal ["My account", "My profile", "Log out"], css_select(".dropdown-menu a").map { |a| a.text.strip }
    assert_select ".dropdown-menu a[href=?]", edit_user_registration_path
    assert_select ".dropdown-menu", text: /lea@test\.io/, count: 0
  end

  test "My account shows the picture, the name, the email and the password fields, no delete" do
    get edit_user_registration_path
    assert_response :success
    assert_select "h1", "My account"
    assert_select ".account-avatar[href=?]", avatar_path, text: /Change picture/
    assert_select "input[name='user[username]'][value='Lea']"
    assert_select "input[name='user[email]'][value='lea@test.io']"
    assert_select "input[name='user[password]']"
    assert_select "input[name='user[current_password]']"
    assert_select "form[action=?] input[name=_method][value=delete]", user_registration_path, 0
  end

  test "the name changes without the password" do
    update_account(username: "Léa D.")
    assert_redirected_to edit_user_registration_path
    assert_equal "Léa D.", @lea.reload.username

    update_account(username: "")
    assert_response :unprocessable_entity
    assert_equal "Léa D.", @lea.reload.username
  end

  test "the email and the password change only with the current password" do
    update_account(email: "new@test.io")
    assert_response :unprocessable_entity
    assert_equal "lea@test.io", @lea.reload.email

    update_account(email: "new@test.io", current_password: "secret123")
    assert_redirected_to edit_user_registration_path
    assert_equal "new@test.io", @lea.reload.email

    update_account(password: "newpass123", password_confirmation: "newpass123")
    assert_response :unprocessable_entity
    assert @lea.reload.valid_password?("secret123")

    update_account(password: "newpass123", password_confirmation: "newpass123", current_password: "secret123")
    assert_redirected_to edit_user_registration_path
    assert @lea.reload.valid_password?("newpass123")
  end

  test "the account can't be deleted" do
    assert_no_difference -> { User.count } do
      delete user_registration_path
    end
    assert_redirected_to edit_user_registration_path
  end

  test "choosing a picture: 50 pictures and the initial, shown in the navbar" do
    get avatar_path
    assert_response :success
    assert_equal 50, User::AVATARS.size
    assert_equal "aido", User::AVATARS.first
    assert_select "input[name=avatar]", User::AVATARS.size + 1
    assert_select "#avatar_none[checked]"
    assert_select ".avatar-preview .avatar-initial", "L"

    patch avatar_path, params: { avatar: "surf" }
    assert_redirected_to edit_user_registration_path
    assert_equal "surf", @lea.reload.avatar

    get avatar_path
    assert_select "#avatar_surf[checked]"
    assert_select ".avatar-preview img.avatar-img[src*=?]", "avatars/surf"
    assert_select "#navbarDropdown img.avatar-img[src*=?]", "avatars/surf"

    patch avatar_path, params: { avatar: "" }
    assert_nil @lea.reload.avatar, "back to the initial"
  end

  test "an unknown or old picture is refused" do
    %w[../secret surfeur].each do |name|
      patch avatar_path, params: { avatar: name }
      assert_response :unprocessable_entity
      assert_nil @lea.reload.avatar
    end
  end
end
