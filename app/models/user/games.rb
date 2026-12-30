# frozen_string_literal: true

# Games: attempts, Word Hunt finds, quiz questions already seen, and the live
# Bible Quiz matches they host.
module User::Games
  extend ActiveSupport::Concern

  included do
    has_many :game_attempts, dependent: :destroy
    has_many :word_hunt_finds, dependent: :destroy
    has_many :user_seen_quiz_questions, dependent: :delete_all
    # Live Bible Quiz matches they started; their alerts go with them.
    has_many :hosted_quiz_duels, class_name: "QuizDuel", foreign_key: :host_id, dependent: :destroy, inverse_of: :host
  end
end
