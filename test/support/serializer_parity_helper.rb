# frozen_string_literal: true

# Checks that a serializer returns everything the legacy `summary_to_json` / `detail_to_json` returned.
# Temporary: to be removed with the last legacy method.
module SerializerParityHelper
  # `renamed`: legacy keys with a new name, at any depth (e.g. { creator: :user })
  # Keys added by the serializer are accepted, missing keys and different values are not.
  def assert_serializer_parity(legacy, serializer, renamed: {})
    differences = parity_differences(legacy.as_json, serializer.flat_hash.as_json, renamed.stringify_keys.transform_values(&:to_s))

    assert_empty differences, "Differences with the legacy JSON:\n#{differences.join("\n")}"
  end

  private

  def parity_differences(legacy, current, renamed, path = "")
    if legacy.is_a?(Hash) && current.is_a?(Hash)
      legacy.flat_map do |key, value|
        new_key = renamed.fetch(key, key)
        key_path = [ path.presence, new_key ].compact.join(".")
        next [ "#{key_path}: missing" ] unless current.key?(new_key)

        parity_differences(value, current[new_key], renamed, key_path)
      end
    elsif legacy.is_a?(Array) && current.is_a?(Array) && legacy.size == current.size
      legacy.each_with_index.flat_map { |value, index| parity_differences(value, current[index], renamed, "#{path}[#{index}]") }
    else
      legacy == current ? [] : [ "#{path}: #{legacy.inspect} became #{current.inspect}" ]
    end
  end
end
