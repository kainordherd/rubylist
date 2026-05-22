class RepliesController < ApplicationController
  before_action :require_login
  before_action :set_group
  before_action :authorize_group!
  before_action :set_parent_message

  def new
    @subject = reply_subject(@parent_message.subject)
    @body_text = ""
  end

  def create
    @subject = reply_params[:subject]
    @body_text = reply_params[:body_text]
    result = Email::WebPost.new(
      group: @group,
      user: current_user,
      subject: @subject,
      body_text: @body_text,
      parent_message: @parent_message,
      ip: request.remote_ip,
      user_agent: request.user_agent
    ).call

    return redirect_after_reply(result) if result.success

    @form_errors = [ result.error ]
    render :new, status: :unprocessable_entity
  end

  private

  def set_group
    @group = DiscussionGroup.find_by!(slug: params[:group_id])
  end

  def authorize_group!
    return if @group.visible_to?(current_user)

    redirect_to groups_path, alert: "You are not authorized to reply in that group."
  end

  def set_parent_message
    @parent_message = @group.email_messages.in_archive.find(params[:message_id])
  end

  def reply_params
    params.require(:reply).permit(:subject, :body_text)
  end

  def reply_subject(subject)
    subject.to_s.match?(/\Are:/i) ? subject : "Re: #{subject}"
  end

  def redirect_after_reply(result)
    if result.moderation_record
      redirect_to group_message_path(@group, @parent_message), notice: result.notice
    else
      redirect_to group_message_path(@group, result.message), notice: result.notice
    end
  end
end
