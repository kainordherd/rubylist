class AttachmentsController < ApplicationController
  before_action :require_login

  def show
    group = DiscussionGroup.find_by!(slug: params[:group_id])
    return redirect_to(groups_path, alert: "You are not authorized to download that attachment.") unless group.visible_to?(current_user)

    message = group.email_messages.find(params[:message_id])
    attachment = message.email_attachments.accepted.find(params[:id])
    path = attachment.safe_storage_path
    return head :not_found unless path.exist?

    audit!("attachment.download", auditable: attachment, metadata: { email_message_id: message.id })
    send_data path.binread, filename: attachment.safe_filename, type: "application/octet-stream", disposition: "attachment"
  end
end
