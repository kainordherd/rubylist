class ArchivesController < ApplicationController
  before_action :require_login
  before_action :set_group
  before_action :authorize_group!
  before_action :set_archive_months

  def year
    @year = archive_year
    @messages = archive_messages
      .where(received_at: year_range(@year))
      .order(:received_at, :id)
      .includes(:message_thread)
      .to_a
    @messages_by_month = @messages.group_by { |message| message.received_at.month }
    @previous_year = archive_years.select { |year| year < @year }.max
    @next_year = archive_years.select { |year| year > @year }.min
  end

  def month
    @month_date = archive_month
    @messages = archive_messages
      .where(received_at: @month_date...@month_date.next_month)
      .order(:received_at, :id)
      .includes(:message_thread)
      .to_a
    @messages_by_day = @messages.group_by { |message| message.received_at.to_date }
    @calendar_weeks = calendar_weeks(@month_date)
    archive_month_dates = @archive_months.keys.map { |(year, month)| Date.new(year, month, 1) }.sort
    @previous_month = archive_month_dates.select { |date| date < @month_date }.last
    @next_month = archive_month_dates.select { |date| date > @month_date }.first
  end

  private

  def set_group
    @group = DiscussionGroup.find_by!(slug: params[:group_id])
  end

  def authorize_group!
    return if @group.visible_to?(current_user)

    redirect_to groups_path, alert: "You are not authorized to view that archive."
  end

  def archive_messages
    @archive_messages ||= @group.email_messages.in_archive
  end

  def set_archive_months
    @archive_months = archive_messages
      .reorder(nil)
      .group(
        Arel.sql("EXTRACT(YEAR FROM received_at)::integer"),
        Arel.sql("EXTRACT(MONTH FROM received_at)::integer")
      )
      .count
  end

  def archive_years
    @archive_months.keys.map(&:first).uniq
  end

  def archive_year
    year = Integer(params[:year], exception: false)
    raise ActiveRecord::RecordNotFound unless year&.between?(1970, 9999)

    year
  end

  def archive_month
    year = archive_year
    month = Integer(params[:month], exception: false)
    raise ActiveRecord::RecordNotFound unless month&.between?(1, 12)

    Date.new(year, month, 1)
  end

  def year_range(year)
    Date.new(year, 1, 1)...Date.new(year + 1, 1, 1)
  end

  def calendar_weeks(month_date)
    start_date = month_date.beginning_of_month.beginning_of_week(:monday)
    end_date = month_date.end_of_month.end_of_week(:monday)
    (start_date..end_date).each_slice(7).to_a
  end
end
