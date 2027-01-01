# frozen_string_literal: true

namespace :refresh_data do
  task :crag, %i[out] => :environment do |_t, args|
    out = args[:out] || $stdout

    crag_count = Crag.count

    Crag.find_each do |crag|
      out.puts ""
      out.puts "#{crag.id} / #{crag_count} : Refresh crag #{crag.name}"

      out.puts " -> update climbing type"
      crag.update_climbing_type!

      out.puts " -> update grade gap"
      crag.update_gap!
    end

    out.puts "End"
  end

  task :crag_sector, %i[out] => :environment do |_t, args|
    out = args[:out] || $stdout

    crag_sector_count = CragSector.count

    CragSector.find_each do |crag_sector|
      out.puts ""
      out.puts "#{crag_sector.id} / #{crag_sector_count} : Refresh crag sector #{crag_sector.name}"

      out.puts " -> update grade gap"
      crag_sector.update_gap!
    end

    out.puts "End"
  end

  task :crag_route, %i[out] => :environment do |_t, args|
    out = args[:out] || $stdout

    crag_route_count = CragRoute.count

    CragRoute.find_each do |crag_route|
      out.puts ""
      out.puts "#{crag_route.id} / #{crag_route_count} : Refresh crag route #{crag_route.name}"

      out.puts " -> set location"
      crag_route.set_location

      out.puts " -> update from ascents"
      crag_route.skip_update_gap_grade = true
      crag_route.update_form_ascents!
    end

    out.puts "End"
  end

  # Prepares the pages of the towns that have no stored version, the most populated first
  # bin/rails "refresh_data:towns[1000]"
  task :towns, %i[limit out] => :environment do |_t, args|
    out = args[:out] || $stdout

    town_ids = Town.where.missing(:town_json_objects).order(population: :desc).limit(args[:limit].presence || 1000).ids
    town_ids.each { |town_id| HistorizeTownJob.perform_later(town_id) }

    out.puts "#{town_ids.size} towns queued"
  end
end
