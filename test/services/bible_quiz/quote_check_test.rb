# frozen_string_literal: true

require "test_helper"

# The quoted verse must really be where the question says (questions players
# reported, 30 November – 1 December 2026).
class BibleQuiz::QuoteCheckTest < ActiveSupport::TestCase
  include BibleTextFixture

  setup { seed_bible_text }

  def check(**kw) = BibleQuiz::QuoteCheck.call(**kw)

  test "a reference question marked at the wrong verse is fixed when the real place is a choice" do
    r = check(kind: "reference", prompt: "What is the chapter:verse for this: 'But now are ye light in the Lord: walk as children of light.'?",
              choices: [ "Romans 13:12", "Ephesians 5:8", "Romans 10:9", "Romans 12:2" ], correct_index: 0,
              reference: "Romans 13:12", explanation: "But now are ye light in the Lord: walk as children of light. (Romans 13:12)")
    assert_equal :fixed, r.status
    assert_equal 1, r.correct_index
    assert_equal "Ephesians 5:8", r.reference
    assert_includes r.explanation, "For ye were sometimes darkness"
  end

  test "…and dropped when no choice is the real place" do
    r = check(kind: "reference", prompt: "What is the chapter:verse for 'For I say unto you, that every idle word that men shall speak, they shall give account thereof in the day of judgment.'?",
              choices: [ "Luke 12:24", "Luke 12:36", "Luke 12:16", "Luke 12:20" ], correct_index: 1, reference: "Luke 12:36")
    assert_equal :wrong, r.status
    assert_match(/Matthew 12:36/, r.reason)
  end

  test "a which-book question whose saying is in several of the choices is dropped" do
    r = check(kind: "which_book", prompt: "Which book contains the verse: 'The just shall live by faith.'?",
              choices: [ "James", "Galatians", "Romans", "Hebrews" ], correct_index: 1, reference: "Galatians 3:11")
    assert_equal :wrong, r.status
  end

  test "a right fill-in-the-blank keeps its answer but its misquoted explanation becomes the KJV verse" do
    r = check(kind: "fill_blank", prompt: "For if ye turn again to the Lord, your brethren and your children shall find ______ before them that lead them away captive.",
              choices: [ "compassion", "mercy", "grace", "repentance" ], correct_index: 0, reference: "2 Chronicles 30:9",
              explanation: "For if ye turn again to the Lord, your brethren and your children shall find repentance before them that lead them away captive. (2 Chronicles 30:9)")
    assert_equal :ok, r.status
    assert_equal 0, r.correct_index
    assert_includes r.explanation, "shall find compassion"
    assert_not_includes r.explanation, "repentance"
  end

  test "a quote that runs across two verses is still found (the lost sheep)" do
    r = check(kind: "reference", prompt: "What is the chapter:verse for 'And he spake this parable unto them, saying, What man of you, having an hundred sheep, if he lose one of them, doth not leave the ninety and nine in the wilderness, and go after that which is lost, until he find it?'",
              choices: [ "Matthew 18:12", "Luke 15:4", "John 10:11", "Mark 10:14" ], correct_index: 0, reference: "Matthew 18:12")
    assert_equal :fixed, r.status
    assert_equal "Luke 15:4", r.reference
  end

  test "words found in several places, none of them the marked one, retire the question rather than guess" do
    r = check(kind: "reference", prompt: "Where is 'The just shall live by faith'?",
              choices: [ "Romans 1:17", "Habakkuk 1:1", "James 2:20", "Acts 2:38" ], correct_index: 3, reference: "Acts 2:38")
    assert_equal :wrong, r.status
  end

  test "a correct question passes untouched" do
    r = check(kind: "reference", prompt: "Where is 'I can do all things through Christ which strengtheneth me'?",
              choices: [ "Philippians 4:13", "Romans 8:28", "John 3:16", "Isaiah 40:31" ], correct_index: 0,
              reference: "Philippians 4:13", explanation: "I can do all things through Christ which strengtheneth me. (Philippians 4:13)")
    assert_equal :ok, r.status
    assert_equal "Philippians 4:13", r.reference
  end

  test "the audit fixes, retires and closes the reports" do
    reporter = User.create!(username: "quote_rep", email: "quote_rep@example.com", password: SecureRandom.base58(16))
    q = BibleQuizQuestion.new(kind: "reference", difficulty: "hard", theme: "holiness",
                              prompt: "What is the chapter:verse for this: 'But now are ye light in the Lord: walk as children of light.'?",
                              choices: [ "Romans 13:12", "Ephesians 5:8", "Romans 10:9", "Romans 12:2" ], correct_index: 0,
                              reference: "Romans 13:12", explanation: "x")
    q.fingerprint = SecureRandom.hex(20)
    q.save!(validate: false)
    report = Report.create!(reporter: reporter, reportable: q, reason: "Quiz question: Wrong answer.")

    summary = BibleQuiz::Audit.new(apply: true, out: StringIO.new).call
    assert_equal 1, summary.quotes_fixed
    q.reload
    assert_equal "Ephesians 5:8", q.choices[q.correct_index]
    assert_equal "Ephesians 5:8", q.reference
    assert_not report.reload.pending?
  end

  test "reports on a question retired earlier are closed too" do
    reporter = User.create!(username: "quote_rep2", email: "quote_rep2@example.com", password: SecureRandom.base58(16))
    q = BibleQuizQuestion.new(kind: "what_does", difficulty: "easy", theme: "faith", prompt: "What does it mean?",
                              choices: %w[a b c d], correct_index: 0, reference: "Genesis 1:1", explanation: "x")
    q.fingerprint = SecureRandom.hex(20)
    q.save!(validate: false)
    q.retire!
    report = Report.create!(reporter: reporter, reportable: q, reason: "Quiz question: Unclear question.")
    BibleQuiz::Audit.new(apply: true, out: StringIO.new).call
    assert_not report.reload.pending?
  end
end
