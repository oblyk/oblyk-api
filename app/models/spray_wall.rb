# frozen_string_literal: true

class SprayWall < ApplicationRecord
  include Archivable
  include AttachmentResizable

  belongs_to :gym
  belongs_to :gym_sector, optional: true
  has_many :spray_wall_routes, dependent: :destroy
  has_many :spray_wall_holds, dependent: :destroy
  has_many :spray_wall_pipelines, dependent: :destroy

  scope :published, -> { where(draft: false) }
  scope :unpublished, -> { where(draft: true) }
  scope :active, -> { where(draft: false, archived_at: nil) }

  validate :gym_sector_in_gym
  validate :picture_locked_by_holds, on: :update
  validates :picture, presence: true, on: :create

  before_create :set_number
  before_destroy :check_no_other_users_ascents, prepend: true

  has_one_attached :picture


  def title
    name || "Spray Wall ##{number}"
  end

  def app_path
    "/gyms/#{gym_id}/#{gym.slug_name}/spray-walls/#{id}"
  end

  def admin_app_path
    "/gyms/#{gym_id}/#{gym.slug_name}/admins/spray-walls/#{id}"
  end

  def set_picture_dimension!
    return unless picture.attached?

    meta = ActiveStorage::Analyzer::ImageAnalyzer::Vips.new(picture.blob).metadata

    self.picture_height = meta[:height]
    self.picture_width = meta[:width]
    save
  end

  def destroyable?
    spray_wall_routes.empty?
  end

  def picture_url
    return nil unless picture.attached?

    if Rails.application.config.cdn_storage_services.include? Rails.application.config.active_storage.service
      # Use CLOUDFLARE R2 CDN
      "#{ENV.fetch('CLOUDFLARE_R2_DOMAIN', ENV.fetch('OBLYK_API_URL', nil))}/#{picture&.blob&.key}"

    else
      # Use local active storage
      "#{ENV.fetch('OBLYK_API_URL', nil)}#{Rails.application.routes.url_helpers.polymorphic_url(picture, only_path: true)}"
    end
  end

  def broadcast
    data = {
      spray_wall: SprayWallSerializer.new(self).serializable_hash,
      spray_wall_pipelines: SprayWallPipelineSerializer.new(spray_wall_pipelines).serializable_hash
    }
    SprayWallEditorChannel.broadcast_to self, data
  end

  def publish!
    update_attribute :draft, false
  end

  def unpublish!
    update_attribute :draft, true
  end

  def refresh_spray_wall_users_count!
    self.spray_wall_users_count = spray_wall_routes.distinct.count(:user_id)
    save
  end

  private

  def check_no_other_users_ascents
    other_users_ascents = AscentSprayWallRoute.joins(:spray_wall_route)
                                              .where(spray_wall_routes: { spray_wall_id: id })
                                              .where("ascents.user_id <> spray_wall_routes.user_id")
    return unless other_users_ascents.exists?

    errors.add(:base, "has_other_users_ascents")
    throw :abort
  end

  # Hold coordinates are relative to the picture: the picture can't change once holds exist
  def picture_locked_by_holds
    return unless attachment_changes.key?("picture")
    return unless spray_wall_holds.exists?

    errors.add(:picture, "locked_by_holds")
  end

  def gym_sector_in_gym
    return if gym_sector_id.blank? && gym_sector.nil?
    return if gym_sector&.gym_space&.gym_id == gym_id

    errors.add(:gym_sector_id, "must_belong_to_gym")
  end

  def set_number
    self.number = (gym.spray_walls.maximum(:number) || 0) + 1
  end
end
