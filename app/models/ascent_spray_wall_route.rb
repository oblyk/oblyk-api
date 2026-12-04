# frozen_string_literal: true

class AscentSprayWallRoute < Ascent
  belongs_to :spray_wall_route
  belongs_to :gym
  belongs_to :user
  belongs_to :color_system_line, optional: true
  has_one :ascent_comment, class_name: "Comment", as: :commentable, dependent: :destroy

  before_validation :historize_ascents
  validate :gym_grade_level_validation

  after_destroy :update_spray_wall_route!
  after_save :update_spray_wall_route!

  def commentary_public!
    return if comment.blank?
    return if ascent_comment.present?

    self.ascent_comment = Comment.new(
      body: comment,
      user: user,
      created_at: created_at,
      updated_at: updated_at
    )
    update_column :comment, nil
  end

  private

  def update_spray_wall_route!
    return unless spray_wall_route
    return if destroyed_by_association

    spray_wall_route.refresh_count!
  end

  def historize_ascents
    return unless spray_wall_route

    self.climbing_type = Climb::SPRAY_WALL
    self.gym = spray_wall_route.gym

    # Historize grade like 7a, 6b+
    if min_grade_text.present?
      self.max_grade_text = min_grade_text
      grade_value = Grade.to_value(min_grade_text)
      self.max_grade_value = grade_value
      self.min_grade_value = grade_value
    end

    # Historize grade like blue, red, etc.
    if gym_grade_level.present?
      level = spray_wall_level_at(gym_grade_level)
      return unless level

      self.gym_grade_level_length = spray_wall_gym_level.levels.size
      self.gym_grade_level_color = level["color"]
      self.gym_grade_sub_level_max = spray_wall_gym_level.sub_level_max if spray_wall_gym_level.sub_level_enabled
    end
  end

  def spray_wall_gym_level
    @spray_wall_gym_level ||= spray_wall_route&.gym&.spray_wall_level
  end

  # Return nil if level doesn't exist (no GymLevel, no levels, index out of range or negative)
  def spray_wall_level_at(index)
    return if index.nil? || index.negative?

    spray_wall_gym_level&.levels&.[](index)
  end

  def gym_grade_level_validation
    return if gym_grade_level.nil?
    return if spray_wall_level_at(gym_grade_level)

    errors.add(:gym_grade_level, I18n.t("activerecord.errors.messages.inclusion"))
  end
end
