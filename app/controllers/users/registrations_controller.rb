# My account (/users/edit): name, email and password.
# The current password is asked only to change the email or the password, not the name.
# Accounts cannot be deleted from the app.
class Users::RegistrationsController < Devise::RegistrationsController
  def destroy
    redirect_to edit_user_registration_path, alert: "Accounts can't be deleted from the app."
  end

  protected

  def update_resource(resource, params)
    if sensitive_change?(resource, params)
      resource.update_with_password(params)
    else
      resource.update_without_password(params.except(:current_password))
    end
  end

  def after_update_path_for(_resource)
    edit_user_registration_path
  end

  private

  def sensitive_change?(resource, params)
    params[:password].present? || params[:password_confirmation].present? ||
      (params.key?(:email) && params[:email].to_s.strip.casecmp(resource.email.to_s) != 0)
  end
end
