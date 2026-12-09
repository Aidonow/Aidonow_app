# PATCH /notifications/:id/read — sent by a pop-up once shown (toast_controller.js): not shown again
class NotificationsController < ApplicationController
  def read
    skip_authorization # only the member's own notifications can be found
    current_user.notifications.find(params[:id]).read!
    head :no_content
  end
end
