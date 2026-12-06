# frozen_string_literal: true

class GymSector < ApplicationRecord
  include StripTagable
  include SoftDeletable

  belongs_to :gym_space
  has_one :gym, through: :gym_space
  has_many :gym_routes
  has_many :gym_route_covers, through: :gym_routes
  has_many :spray_walls
  has_many :active_spray_walls, -> { active }, class_name: "SprayWall"

  validates :name, :height, presence: true
  validates :climbing_type, inclusion: { in: Climb::GYM_LIST }

  delegate :anchor, to: :gym_space

  after_save :remove_routes_cache
  after_save :historize_svg_sectors!

  default_scope { order(:order) }

  def app_path
    "/gyms/#{gym_space.gym.id}/#{gym_space.gym.slug_name}/spaces/#{gym_space.id}/#{gym_space.slug_name}?sector=#{id}"
  end

  def sector_app_path
    "/gyms/#{gym_space.gym.id}/#{gym_space.gym.slug_name}/spaces/#{gym_space.id}/#{gym_space.slug_name}/sectors/#{id}"
  end

  def summary_to_json
    Rails.cache.fetch("#{cache_key_with_version}/summary_gym_sector", expires_in: 28.days) do
      {
        id: id,
        name: name,
        app_path: app_path,
        sector_app_path: sector_app_path,
        order: order,
        description: description,
        group_sector_name: group_sector_name,
        climbing_type: climbing_type,
        height: height,
        polygon: polygon,
        three_d_path: three_d_path,
        three_d_height: three_d_height,
        three_d_elevated: three_d_elevated,
        gym_space_id: gym_space_id,
        can_be_more_than_one_pitch: can_be_more_than_one_pitch,
        min_anchor_number: min_anchor_number,
        max_anchor_number: max_anchor_number,
        anchor_ranges: anchor_ranges,
        anchor: anchor,
        have_three_d_path: three_d_path?,
        three_d_label_options: three_d_label_options,
        linear_metre: linear_metre,
        developed_metre: developed_metre,
        category_name: category_name,
        average_opening_time: average_opening_time,
        gym: {
          id: gym.id,
          slug_name: gym.slug_name
        },
        gym_space: {
          id: gym_space.id,
          slug_name: gym_space.slug_name,
          app_path: gym_space.app_path
        }
      }
    end
  end

  def detail_to_json
    summary_to_json
  end

  def destroy
    return if deleted?

    ActiveRecord::Base.transaction do
      gym_routes.mounted.find_each(&:dismount!)
      delete
    end
  end

  def three_d_path?
    three_d_path.present?
  end

  def delete_summary_cache
    Rails.cache.delete("#{cache_key_with_version}/summary_gym_sector")
  end

  def anchor_ranges
    return [] if max_anchor_number.blank? || min_anchor_number.blank?

    if max_anchor_number >= min_anchor_number
      (min_anchor_number..max_anchor_number).to_a
    else
      (max_anchor_number..min_anchor_number).to_a
    end
  end

  private

  def remove_routes_cache
    return unless saved_change_to_name?

    gym_routes.find_each(&:delete_summary_cache)
  end

  def historize_svg_sectors!
    gym_space.historize_svg_sectors! if saved_change_to_polygon? || saved_change_to_three_d_path?
  end
end
