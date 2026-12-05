class ChangeSprayHoldsRules < ActiveRecord::Migration[8.1]
  def change
    add_column :spray_wall_route_holds, :hold_usage, :string, after: :hold_type # hand, hand_or_foot, foot
    add_column :spray_wall_holds, :hidden_hold, :boolean, default: false, after: :active
    add_column :spray_wall_routes, :authorize_little_foot_holds, :boolean, default: false, after: :sub_level_max
    add_column :spray_wall_routes, :authorize_volume_foot_holds, :boolean, default: false, after: :authorize_little_foot_holds
    remove_column :spray_wall_routes, :foot_authorization
  end
end
