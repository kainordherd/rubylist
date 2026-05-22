class SearchController < ApplicationController
  SEARCH_VECTOR = <<~SQL.squish
    to_tsvector(
      'simple',
      coalesce(subject, '') || ' ' ||
      coalesce(from_name, '') || ' ' ||
      coalesce(from_email::text, '') || ' ' ||
      coalesce(body_text, '')
    )
  SQL

  before_action :require_login
  before_action :set_group
  before_action :authorize_group!

  def index
    @query = params[:q].to_s.strip
    @messages = []
    return if @query.blank?

    tsquery = ApplicationRecord.sanitize_sql_array([ "websearch_to_tsquery('simple', ?)", @query ])
    @messages = @group.email_messages
      .in_archive
      .where("#{SEARCH_VECTOR} @@ #{tsquery}")
      .order(Arel.sql("ts_rank_cd(#{SEARCH_VECTOR}, #{tsquery}) DESC, received_at DESC, id DESC"))
      .limit(200)
  end

  private

  def set_group
    @group = DiscussionGroup.find_by!(slug: params[:group_id])
  end

  def authorize_group!
    return if @group.visible_to?(current_user)

    redirect_to groups_path, alert: "You are not authorized to search that archive."
  end
end
