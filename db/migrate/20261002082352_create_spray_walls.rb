class CreateSprayWalls < ActiveRecord::Migration[8.1]
  def change
    create_table :spray_walls do |t|
      t.string :name
      t.integer :number
      t.references :gym, foreign_key: true
      t.references :gym_sector, foreign_key: true
      t.boolean :draft, default: true
      t.integer :picture_height
      t.integer :picture_width
      t.datetime :opened_at
      t.datetime :archived_at
      t.integer :spray_wall_holds_count, default: 0
      t.integer :spray_wall_routes_count, default: 0
      t.integer :spray_wall_users_count, default: 0
      t.timestamps
    end

    create_table :spray_wall_holds do |t|
      t.references :spray_wall, foreign_key: true
      t.json :points, null: false
      t.float :cx, null: false
      t.float :cy, null: false
      t.float :area, null: false
      t.float :min_x, null: false
      t.float :min_y, null: false
      t.float :max_x, null: false
      t.float :max_y, null: false
      t.float :confidence
      t.boolean :active, default: true
      t.string  :source, null: false, default: "manual"
      t.integer :spray_wall_route_holds_count, default: 0
      t.timestamps
    end

    create_table :outline_holds_ai_services do |t|
      t.string :name
      t.text :description
      t.integer :order
      t.decimal :version, precision: 6, scale: 1
      t.string :service_class
      t.text :end_point
      t.text :api_key
      t.datetime :archived_at
      t.boolean :experimental, default: false
      t.timestamps
    end

    create_table :spray_wall_pipelines do |t|
      t.references :spray_wall, foreign_key: true
      t.references :outline_holds_ai_service, foreign_key: true
      t.string :status
      t.json :body
      t.datetime :start_at
      t.datetime :end_at
      t.integer :detected_holds_count
      t.timestamps
    end

    create_table :spray_wall_routes do |t|
      t.references :spray_wall, foreign_key: true
      t.references :spray_wall_route_parent, index: true, foreign_key: { to_table: :spray_wall_routes }
      t.references :user, foreign_key: true
      t.string :name
      t.text :comment
      t.json :styles
      # Difficulty
      t.integer :level_index
      t.integer :level_length
      t.string :level_color
      t.string :grade_text
      t.integer :grade_value
      t.integer :sub_level
      t.integer :sub_level_max
      # Options
      t.string :foot_authorization # no foot, only small foot, free foot, hand
      t.boolean :circus
      # Count historisation
      t.integer :spray_wall_holds_count, default: 0
      t.integer :ascents_count, default: 0
      t.integer :comments_count, default: 0
      t.integer :all_comments_count, default: 0
      t.integer :likes_count, default: 0
      t.integer :videos_count, default: 0
      t.integer :spray_wall_route_variants_count, default: 0
      t.datetime :archived_at
      t.timestamps
    end

    create_table :spray_wall_route_holds do |t|
      t.references :spray_wall_route, foreign_key: true
      t.references :spray_wall_hold, foreign_key: true
      t.string :hold_type # start, top, middle, foot, etc.
      t.string :hold_rule # left hand, right hand, etc.
      t.integer :number
    end
    add_index :spray_wall_route_holds, %i[spray_wall_route_id spray_wall_hold_id], unique: true

    add_reference :ascents, :spray_wall_route, after: :gym_route_id
    add_column :ascents, :gym_grade_level_length, :integer, after: :gym_grade_level
    add_column :ascents, :gym_grade_level_color, :string, after: :gym_grade_level_length
    add_column :ascents, :gym_grade_sub_level, :integer, after: :gym_grade_level_color
    add_column :ascents, :gym_grade_sub_level_max, :integer, after: :gym_grade_sub_level
  end
end
