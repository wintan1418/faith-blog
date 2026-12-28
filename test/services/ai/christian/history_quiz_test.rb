# frozen_string_literal: true

require "test_helper"

class Ai::Christian::HistoryQuizTest < ActiveSupport::TestCase
  def reply(text) = { "content" => [ { "type" => "text", "text" => text } ] }

  def round_json
    { questions: Array.new(5) do |i|
      { prompt: "In what year did Luther post the Ninety-Five Theses? #{i}", choices: %w[1517 1521 1492 1611],
        correct_index: 0, reference: "Wittenberg, 1517", explanation: "31 October 1517." }
    end }.to_json
  end

  test "asks for a reply long enough for five questions" do
    asked = nil
    fake = ->(**kw) { asked = kw[:max_tokens]; reply(round_json) }
    Ai::Moderation::Client.stub(:call, fake) do
      assert_equal 5, Ai::Christian::HistoryQuiz.call.size
    end
    assert_operator asked, :>=, 2000
  end

  test "tries once more when the reply is cut off" do
    replies = [ reply(round_json[0, 300]), reply(round_json) ]
    Ai::Moderation::Client.stub(:call, ->(**) { replies.shift }) do
      assert_equal 5, Ai::Christian::HistoryQuiz.call.size
    end
  end
end
