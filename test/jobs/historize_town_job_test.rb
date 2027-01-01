# frozen_string_literal: true

require "test_helper"

class HistorizeTownJobTest < ActiveJob::TestCase
  setup do
    @town = towns(:valence)
  end

  test "it calls historize! on the town" do
    mock = Minitest::Mock.new
    mock.expect :historize!, true

    Town.stub :find, mock do
      HistorizeTownJob.perform_now(@town.id)
    end

    assert_mock mock
  end

  test "it historizes the town correctly" do
    TownJsonObject.where(town: @town).destroy_all

    assert_difference "TownJsonObject.count", 1 do
      HistorizeTownJob.perform_now(@town.id)
    end

    town_json_object = TownJsonObject.last

    assert_equal @town.id, town_json_object.town_id
    assert_not_nil town_json_object.json_object
  end

  test "it retries when another job has just stored the same version" do
    calls = 0
    historize = lambda do
      calls += 1
      raise ActiveRecord::RecordNotUnique, "Duplicate entry" if calls == 1
    end

    @town.stub(:historize!, historize) do
      Town.stub(:find, @town) do
        perform_enqueued_jobs { HistorizeTownJob.perform_later(@town.id) }
      end
    end

    assert_equal 2, calls
  end

  test "it raises error if town does not exist" do
    assert_raises(ActiveRecord::RecordNotFound) do
      HistorizeTownJob.perform_now(0)
    end
  end
end
