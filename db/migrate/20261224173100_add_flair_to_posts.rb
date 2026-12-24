# Flair: the author's own one-word label on a breath (Win, Question, Hiring,
# Open to work, Resource). Optional, so most breaths have none.
class AddFlairToPosts < ActiveRecord::Migration[8.1]
  def change
    add_column :posts, :flair, :integer
    add_index :posts, :flair, where: "flair IS NOT NULL"
  end
end
