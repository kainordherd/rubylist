class DiscussionGroup < ApplicationRecord
  enum :status, { active: 0, paused: 1, archived: 2 }
  enum :visibility, { listed: 0, private_group: 1 }, prefix: true
  enum :posting_policy, { members_only: 0, moderated_non_members: 1, moderators_only: 2 }, prefix: true
  enum :moderation_policy, { no_moderation: 0, moderate_first_post: 1, moderate_all: 2 }, prefix: true
  enum :archive_visibility, { members_only_archive: 0, public_archive: 1, private_archive: 2 }, prefix: true

  belongs_to :created_by, class_name: "User", optional: true
  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :message_threads, dependent: :destroy
  has_many :email_messages, dependent: :destroy
  has_many :moderation_records, dependent: :destroy
  has_many :delivery_records, dependent: :destroy

  before_validation :normalize_slug
  before_validation :set_list_id
  before_validation :set_default_subject_prefix

  validates :name, :slug, :posting_address, :list_id, presence: true
  validates :slug, uniqueness: true, format: { with: /\A[a-z0-9][a-z0-9-]*[a-z0-9]\z/ }
  validates :posting_address, uniqueness: { case_sensitive: false },
    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :list_id, uniqueness: true
  validates :max_attachment_bytes, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 50.megabytes }

  def to_param
    slug
  end

  def active_memberships
    memberships.active.where(delivery_enabled: true)
  end

  def visible_to?(user)
    return true if archive_visibility_public_archive?
    return false unless user
    return true if user.admin?

    memberships.where(user:, status: [ Membership.statuses[:active], Membership.statuses[:invited] ]).exists?
  end

  def joinable_by?(user)
    return false unless active? && user
    return true if user.admin? || visibility_listed?

    memberships.invited.exists?(user:)
  end

  def ensure_owner_membership!(user)
    membership = memberships.find_or_initialize_by(user:)
    membership.assign_attributes(
      role: :owner,
      status: :active,
      delivery_enabled: true,
      joined_at: membership.joined_at || Time.current,
      left_at: nil,
      suspended_at: nil,
      removed_at: nil,
      changed_by: user
    )
    membership.save!
    membership
  end

  private

  def normalize_slug
    self.slug = slug.presence || name
    self.slug = slug.to_s.parameterize
  end

  def set_list_id
    domain = posting_address.to_s.split("@").last.presence || Rails.application.config.x.mail_domain
    self.list_id = "#{slug}.#{domain}" if slug.present? && list_id.blank?
  end

  def set_default_subject_prefix
    self.subject_prefix = name if subject_prefix.blank? && name.present?
  end
end
