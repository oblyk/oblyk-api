# frozen_string_literal: true

class Organization < ApplicationRecord
  include StripTagable
  include WebUrlValidatable
  include Slugable
  include Emailable

  has_secure_token :api_access_token

  has_many :organization_users
  has_many :users, through: :organization_users

  MAX_PER_USER = 3
  API_USAGE_LIST = %w[study personal commercial institutional ecosystem].freeze

  validates :name, :email, :api_usage_type, presence: true
  validates :name, uniqueness: { case_sensitive: false }, on: :create
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates_web_url :website
  validates :api_usage_type, inclusion: { in: API_USAGE_LIST }

  after_create :send_email_notification
  after_commit :clear_access_token_cache

  def self.from_access_token(token)
    return if token.blank?

    organization = Rails.cache.fetch(access_token_cache_key(token), expires_in: 10.minutes, skip_nil: true) do
      find_by(api_access_token: token)
    end
    # MySQL ignores the case, an API key must match exactly
    organization if organization&.api_access_token == token
  end

  def self.access_token_cache_key(token)
    "organization_by_token/#{Digest::SHA256.hexdigest(token)}"
  end

  # Organizations allowed to use the whole API (the Oblyk app and our own tools).
  # Set in the environment, never by the organization itself: `api_usage_type` is declarative and gives no right.
  def self.internal_ids
    ENV.fetch("INTERNAL_ORGANIZATION_IDS", "").split(",").map(&:to_i).select(&:positive?)
  end

  # Nobody is restricted as long as INTERNAL_ORGANIZATION_IDS is empty
  def third_party?
    internal_ids = self.class.internal_ids
    internal_ids.any? && internal_ids.exclude?(id)
  end

  def app_path
    "/organizations/#{id}/#{slug_name}"
  end

  def refresh_api_access_token!
    regenerate_api_access_token
  end

  def summary_to_json
    {
      id: id,
      name: name,
      app_path: app_path,
      slug_name: slug_name,
      api_usage_type: api_usage_type,
      phone: phone,
      email: email,
      address: address,
      city: city,
      zipcode: zipcode,
      website: website,
      company_registration_number: company_registration_number
    }
  end

  def detail_to_json
    summary_to_json.merge(
      {
        organization_users: organization_users.map { |organization_user| { id: organization_user.id, user: organization_user.user.summary_to_json(with_avatar: false) } },
        history: {
          created_at: created_at,
          updated_at: updated_at
        }
      }
    )
  end

  private

  # A revoked key must stop working immediately
  def clear_access_token_cache
    [ api_access_token, api_access_token_previously_was ].compact.uniq.each do |token|
      Rails.cache.delete(self.class.access_token_cache_key(token))
    end
  end

  def send_email_notification
    OrganizationMailer.with(
      organization_id: id,
      name: name,
      email: email,
      api_usage_type: api_usage_type
    ).new_organization.deliver_later
  end
end
