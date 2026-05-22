class PostsController < ApplicationController
  before_action :require_login
  before_action :set_group
  before_action :authorize_group!

  def new
    @subject = params[:subject].to_s
    @body_text = params[:body_text].to_s
  end

  def create
    @subject = post_params[:subject]
    @body_text = post_params[:body_text]
    result = Email::WebPost.new(
      group: @group,
      user: current_user,
      subject: @subject,
      body_text: @body_text,
      ip: request.remote_ip,
      user_agent: request.user_agent
    ).call

    return redirect_after_post(result) if result.success

    @form_errors = [ result.error ]
    render :new, status: :unprocessable_entity
  end

  private

  def set_group
    @group = DiscussionGroup.find_by!(slug: params[:group_id])
  end

  def authorize_group!
    return if @group.visible_to?(current_user)

    redirect_to groups_path, alert: "You are not authorized to post to that group."
  end

  def post_params
    params.require(:post).permit(:subject, :body_text)
  end

  def redirect_after_post(result)
    if result.moderation_record
      redirect_to group_path(@group), notice: result.notice
    else
      redirect_to group_message_path(@group, result.message), notice: result.notice
    end
  end
end
