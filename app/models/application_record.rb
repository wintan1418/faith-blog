class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # find_or_create_by! for rows a unique index keeps to one per member (a
  # join, an amen, a block…). Two quick taps can both miss the find and race
  # to insert; the loser trips the unique index (or the uniqueness check). The
  # row the winner made is the answer, not a 500. Call it on a scope, e.g.
  # current_user.message_blocks.find_or_create_once_by!(blocked: user).
  def self.find_or_create_once_by!(attributes, &)
    find_by(attributes) || transaction(requires_new: true) { create!(attributes, &) }
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid => e
    find_by(attributes) || raise(e)
  end
end
