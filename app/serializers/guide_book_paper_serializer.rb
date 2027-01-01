# frozen_string_literal: true

class GuideBookPaperSerializer < BaseSerializer
  include AttachmentsSerializerHelper

  has_many :guide_book_paper_questions, lazy_load_data: true
  belongs_to :user, if: proc { |_object, params| with_details?(params, :GuideBookPaper) }

  attributes :id,
             :name,
             :slug_name,
             :app_path,
             :author,
             :editor,
             :publication_year,
             :price_cents,
             :ean,
             :vc_reference,
             :number_of_page,
             :weight,
             :funding_status,
             :follows_count

  attribute :price do |object|
    object.price_cents ? object.price_cents.to_d / 100 : nil
  end

  attribute :photos_count, if: proc { |_object, params| with_details?(params, :GuideBookPaper) } do |object|
    object.all_photos_count
  end

  attribute :crags_count, if: proc { |_object, params| with_details?(params, :GuideBookPaper) } do |object|
    object.crags.count
  end

  attribute :links_count, if: proc { |_object, params| with_details?(params, :GuideBookPaper) } do |object|
    object.links.count
  end

  attribute :versions_count, if: proc { |_object, params| with_details?(params, :GuideBookPaper) } do |object|
    object.versions.count
  end

  attribute :articles_count, if: proc { |_object, params| with_details?(params, :GuideBookPaper) } do |object|
    object.articles_count
  end

  attribute :place_of_sales_count, if: proc { |_object, params| with_details?(params, :GuideBookPaper) } do |object|
    object.place_of_sales.count
  end

  attribute :crags, if: proc { |_object, params| with_details?(params, :GuideBookPaper) } do |object|
    object.crags.map { |crag| { id: crag.id, name: crag.name } }
  end

  # Attribute and not a relationship: the details are not wanted for the next version too
  attribute :next_guide_book_paper, if: proc { |_object, params| with_details?(params, :GuideBookPaper) } do |object|
    next_guide = object.next_guide_book_paper
    new(next_guide, params: { include_attachments: { GuideBookPaper: %i[cover] } }).flat_hash if next_guide
  end

  attribute :history, if: proc { |_object, params| with_details?(params, :GuideBookPaper) } do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end

  def self.cover_attachment(object)
    object.attachment_object(object.cover)
  end

  def self.avatar_attachment(object)
    cover_attachment(object)
  end
end
