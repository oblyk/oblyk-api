# frozen_string_literal: true

class BaseSerializer
  include JSONAPI::Serializer

  def self.include_attribute?(params, attribute, object_key)
    params[:include_attributes]&.fetch(object_key, [])&.include?(attribute)
  end

  # Group of optional attributes, asked with `params: { with_details: [ :Crag ] }`.
  # The type is named because `params` also apply to included records.
  def self.with_details?(params, type)
    params[:with_details]&.include?(type) || false
  end

  ## FLAT HASH

  def flat_hash
    self.class.flatten_hash(serializable_hash)
  end

  def self.flatten_hash(jsonapi_hash)
    jsonapi_hash = jsonapi_hash.deep_symbolize_keys
    index = (jsonapi_hash[:included] || []).index_by { |item| [ item[:type].to_s, item[:id].to_s ] }
    data = jsonapi_hash[:data]

    if data.is_a?(Array)
      data.map { |item| flatten_resource(item, index, []) }
    elsif data
      flatten_resource(data, index, [])
    end
  end

  def self.flatten_resource(resource, index, ancestors)
    key = [ resource[:type].to_s, resource[:id].to_s ]
    flat = { id: resource[:id], type: resource[:type] }.merge(resource[:attributes] || {})

    (resource[:relationships] || {}).each do |name, relationship|
      relation_data = relationship[:data]
      flat[name] = if relation_data.is_a?(Array)
                     relation_data.map { |ref| resolve_reference(ref, index, ancestors + [ key ]) }
                   elsif relation_data
                     resolve_reference(relation_data, index, ancestors + [ key ])
                   end
    end

    flat
  end

  def self.resolve_reference(reference, index, ancestors)
    key = [ reference[:type].to_s, reference[:id].to_s ]
    included = index[key]
    return { id: reference[:id], type: reference[:type] } if included.nil? || ancestors.include?(key)

    flatten_resource(included, index, ancestors)
  end

  private_class_method :flatten_resource, :resolve_reference
end
