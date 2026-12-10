class AddTilesCountToSprayWallPipelines < ActiveRecord::Migration[8.1]
  def change
    add_column :spray_wall_pipelines, :tiles_count, :integer, default: 1, after: :status
    add_column :spray_wall_pipelines, :tiles_processed_count, :integer, default: 0, after: :tiles_count
  end
end
