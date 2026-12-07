# /account/avatar: picks the profile picture (User::AVATARS) or the initial
class AvatarsController < ApplicationController
  before_action { authorize current_user, policy_class: AvatarPolicy }

  def show
  end

  def update
    current_user.avatar = params[:avatar]
    if current_user.save
      redirect_to edit_user_registration_path, notice: "Picture updated.", status: :see_other
    else
      render :show, status: :unprocessable_entity
    end
  end
end
