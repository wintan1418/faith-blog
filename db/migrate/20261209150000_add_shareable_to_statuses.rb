class AddShareableToStatuses < ActiveRecord::Migration[8.1]
  def change
    add_reference :statuses, :shareable, polymorphic: true, index: true
  end
end
