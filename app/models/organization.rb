# frozen_string_literal: true

class Organization < ApplicationRecord
  include StripTagable
  include WebUrlValidatable
  include Slugable
  include Emailable

  has_secure_token :api_access_token

  mattr_accessor :current, instance_accessor: false

  has_many :organization_users
  has_many :users, through: :organization_users

  API_USAGE_LIST = %w[study personal commercial institutional ecosystem].freeze

  validates :name, :email, :api_usage_type, presence: true
  validates :name, uniqueness: { case_sensitive: false }, on: :create
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates_web_url :website
  validates :api_usage_type, inclusion: { in: API_USAGE_LIST }

  after_create :send_email_notification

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

  def send_email_notification
    OrganizationMailer.with(
      organization_id: id,
      name: name,
      email: email,
      api_usage_type: api_usage_type
    ).new_organization.deliver_later
  end
end
