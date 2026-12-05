# frozen_string_literal: true

class SprayWallRoute < ApplicationRecord
  belongs_to :spray_wall, counter_cache: :spray_wall_routes_count
  belongs_to :user
  belongs_to :spray_wall_route_parent, class_name: "SprayWallRoute", optional: true, counter_cache: :spray_wall_route_variants_count
  has_one :gym, through: :spray_wall
  has_many :spray_wall_route_variants, class_name: "SprayWallRoute", dependent: :nullify, foreign_key: :spray_wall_route_parent_id
  has_many :spray_wall_route_holds, dependent: :destroy
  has_many :spray_wall_holds, through: :spray_wall_route_holds
  has_many :ascent_spray_wall_routes, dependent: :destroy
  has_many :likes, as: :likeable, dependent: :destroy
  has_many :comments, as: :commentable, dependent: :destroy
  has_many :videos, as: :viewable, dependent: :destroy
  has_many :notifications, as: :notifiable, dependent: :destroy
  has_many :my_ascents,
           lambda {
             where(user_id: Current.user_id)
               .order(Arel.sql("FIELD(ascent_status, 'onsight', 'flash', 'red_point', 'sent', 'repetition', 'project')"))
           },
           class_name: "AscentSprayWallRoute",
           inverse_of: :spray_wall_route

  LOCKED_VARIANT_ATTRIBUTES = %w[authorize_little_foot_holds authorize_volume_foot_holds circus].freeze

  validate :grade_validation
  validate :level_index_validation
  validate :definition_locked_by_other_users_ascents, on: :update
  validate :spray_wall_route_parent_validation
  validate :spray_wall_route_parent_unchanged, on: :update
  validate :identical_to_parent_validation

  before_validation :set_grade_value
  before_validation :historize_level_information
  before_save :historize_sub_level_max
  after_create :create_variant_notification!
  before_destroy :check_no_other_users_ascents, prepend: true
  after_save :refresh_spray_wall_route_users_count!

  accepts_nested_attributes_for :spray_wall_route_holds, allow_destroy: true

  def spray_wall_route_holds_attributes=(attributes)
    super(sync_route_holds_attributes(attributes))
  end

  def app_path
    "/gyms/#{gym_id}/#{spray_wall.gym.slug_name}/spray-walls/#{spray_wall_id}?spray_wall_route=#{id}"
  end

  def inactive_holds_count
    if spray_wall_route_holds.loaded? && spray_wall_route_holds.all? { |route_hold| route_hold.association(:spray_wall_hold).loaded? }
      spray_wall_route_holds.count { |route_hold| !route_hold.spray_wall_hold.active }
    else
      spray_wall_holds.inactive.count
    end
  end

  def grade_color
    return unless grade_value

    Grade::GRADES_COLOR[grade_value]
  end

  def historize_level_information
    return unless level_index_changed?

    level = spray_wall_level_at(level_index)
    self.level_length = level ? spray_wall_gym_level.levels.size : nil
    self.level_color = level&.dig("color")
  end

  def historize_sub_level_max
    return unless sub_level_changed?
    return if sub_level.blank?

    self.sub_level_max = spray_wall_gym_level.sub_level_max if spray_wall_gym_level&.sub_level_enabled
  end

  def other_users_ascents?
    ascent_spray_wall_routes.where.not(user_id: user_id).exists?
  end

  def other_users_sent_ascents?
    ascent_spray_wall_routes.where.not(user_id: user_id).where.not(ascent_status: "project").exists?
  end

  def refresh_count!
    self.ascents_count = ascent_spray_wall_routes.where.not(ascent_status: %w[project repetition]).distinct.count(:user_id)
    self.all_comments_count = (comments_count || 0) + AscentSprayWallRoute.where(spray_wall_route_id: id).sum(:comments_count)
    save
  end

  def refresh_all_comments_count!
    self.all_comments_count = (comments_count || 0) + AscentSprayWallRoute.where(spray_wall_route_id: id).sum(:comments_count)
    save
  end

  protected

  def definition_signature
    holds = spray_wall_route_holds.reject(&:marked_for_destruction?).map do |route_hold|
      [ route_hold.spray_wall_hold_id, route_hold.hold_type.presence, route_hold.hold_usage.presence, route_hold.hold_rule.presence, route_hold.number ]
    end
    [ authorize_little_foot_holds.present?, authorize_volume_foot_holds.present?, circus.present?, holds.sort_by(&:to_s) ]
  end

  private

  def spray_wall_gym_level
    @spray_wall_gym_level ||= gym&.spray_wall_level
  end

  def spray_wall_level_at(index)
    return if index.nil? || index.negative?

    spray_wall_gym_level&.levels&.[](index)
  end

  def definition_locked_by_other_users_ascents
    return unless definition_changed?
    return unless other_users_sent_ascents?

    errors.add(:base, "locked_by_other_users_ascents")
  end

  def definition_changed?
    return true if LOCKED_VARIANT_ATTRIBUTES.any? { |attribute| will_save_change_to_attribute?(attribute) }
    return false unless spray_wall_route_holds.loaded?

    spray_wall_route_holds.any? do |route_hold|
      route_hold.new_record? || route_hold.marked_for_destruction? || route_hold.changed?
    end
  end

  def level_index_validation
    return if level_index.nil?
    return if spray_wall_level_at(level_index)

    errors.add(:level_index, I18n.t("activerecord.errors.messages.inclusion"))
  end

  def spray_wall_route_parent_validation
    return if spray_wall_route_parent_id.nil?
    return if spray_wall_route_parent && spray_wall_route_parent.spray_wall_id == spray_wall_id

    errors.add(:spray_wall_route_parent_id, I18n.t("activerecord.errors.messages.inclusion"))
  end

  def spray_wall_route_parent_unchanged
    return unless will_save_change_to_spray_wall_route_parent_id?

    errors.add(:spray_wall_route_parent_id, "can_not_be_changed")
  end

  def identical_to_parent_validation
    return if spray_wall_route_parent.nil?
    return unless new_record? || definition_changed?
    return unless definition_signature == spray_wall_route_parent.definition_signature

    errors.add(:base, "identical_to_parent")
  end

  def create_variant_notification!
    return if spray_wall_route_parent.nil?
    return if spray_wall_route_parent.user_id == user_id

    Notification.create(
      notification_type: "new_spray_wall_route_variant",
      notifiable: self,
      user: spray_wall_route_parent.user
    )
  end

  def refresh_spray_wall_route_users_count!
    spray_wall.refresh_spray_wall_users_count!
  end

  def check_no_other_users_ascents
    return unless other_users_ascents?

    errors.add(:base, "has_other_users_ascents")
    throw :abort
  end

  def set_grade_value
    self.grade_value = Grade.to_value(grade_text)
  end

  def grade_validation
    errors.add(:grade_text, I18n.t("activerecord.errors.messages.inclusion")) if grade_text.present? && !Grade.valid?(grade_text)
  end

  def sync_route_holds_attributes(attributes)
    incoming = attributes.respond_to?(:values) ? attributes.values : Array(attributes)
    incoming = incoming.map { |attrs| attrs.to_h.with_indifferent_access }

    # If there are duplicates in the payload, the last occurrence takes precedence
    incoming = incoming.index_by { |attrs| attrs[:spray_wall_hold_id].to_i }.values

    existing = spray_wall_route_holds.to_a.index_by(&:spray_wall_hold_id)

    # 1. Updates / new content
    upserts = incoming.map do |attrs|
      record = existing[attrs[:spray_wall_hold_id].to_i]
      record ? attrs.merge(id: record.id) : attrs.except(:id)
    end

    # 2. Removing what is no longer in the payload
    kept_ids = incoming.map { |attrs| attrs[:spray_wall_hold_id].to_i }
    removals = existing.reject { |hold_id, _| kept_ids.include?(hold_id) }
                       .values
                       .map { |record| { id: record.id, _destroy: true } }

    upserts + removals
  end
end
