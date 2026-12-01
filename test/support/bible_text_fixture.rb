# frozen_string_literal: true

# A few verses of KJV / WEB / BSB text for tests that check quiz phrases
# against the Bible (BibleQuiz::PhraseCheck). Include and call seed_bible_text.
module BibleTextFixture
  VERSES = [
    # [book position, chapter, verse, kjv, web, bsb]
    [ 52, 5, 17, "Pray without ceasing.", "Pray without ceasing.", "Pray without ceasing." ],
    [ 59, 2, 20, "But wilt thou know, O vain man, that faith without works is dead?",
      "But do you want to know, vain man, that faith apart from works is dead?",
      "O foolish man, do you want evidence that faith without deeds is worthless?" ],
    [ 48, 6, 2, "Bear ye one another's burdens, and so fulfil the law of Christ.",
      "Bear one another's burdens, and so fulfill the law of Christ.",
      "Carry one another's burdens, and in this way you will fulfill the law of Christ." ],
    [ 60, 4, 8, "And above all things have fervent charity among yourselves: for charity shall cover the multitude of sins.",
      "And above all things be earnest in your love among yourselves, for love covers a multitude of sins.",
      "Above all, love one another deeply, because love covers over a multitude of sins." ],
    [ 50, 4, 13, "I can do all things through Christ which strengtheneth me.",
      "I can do all things through Christ, who strengthens me.",
      "I can do all things through Christ who gives me strength." ],
    [ 54, 6, 10, "For the love of money is the root of all evil: which while some coveted after, they have erred from the faith.",
      "For the love of money is a root of all kinds of evil.",
      "For the love of money is the root of all kinds of evil." ],
    [ 49, 5, 8, "For ye were sometimes darkness, but now are ye light in the Lord: walk as children of light:",
      "For you were once darkness, but are now light in the Lord. Walk as children of light,",
      "For you were once darkness, but now you are light in the Lord. Walk as children of light," ],
    [ 45, 13, 12, "The night is far spent, the day is at hand: let us therefore cast off the works of darkness, and let us put on the armour of light.",
      "The night is far gone, and the day is near.", "The night is nearly over; the day has drawn near." ],
    [ 40, 12, 36, "But I say unto you, That every idle word that men shall speak, they shall give account thereof in the day of judgment.",
      "I tell you that every idle word that men speak, they will give account of it in the day of judgment.",
      "But I tell you that men will give an account on the day of judgment for every careless word they have spoken." ],
    [ 45, 1, 17, "For therein is the righteousness of God revealed from faith to faith: as it is written, The just shall live by faith.",
      "For in it is revealed God's righteousness from faith to faith. As it is written, \"But the righteous shall live by faith.\"",
      "For the gospel reveals the righteousness of God that comes by faith from start to finish, just as it is written: \"The righteous will live by faith.\"" ],
    [ 48, 3, 11, "But that no man is justified by the law in the sight of God, it is evident: for, The just shall live by faith.",
      "Now that no man is justified by the law before God is evident, for, \"The righteous will live by faith.\"",
      "Now it is clear that no one is justified before God by the law, because, \"The righteous will live by faith.\"" ],
    [ 58, 10, 38, "Now the just shall live by faith: but if any man draw back, my soul shall have no pleasure in him.",
      "But the righteous will live by faith.", "But My righteous one will live by faith." ],
    [ 42, 15, 3, "And he spake this parable unto them, saying,", "He told them this parable.", "So Jesus told them this parable:" ],
    [ 42, 15, 4, "What man of you, having an hundred sheep, if he lose one of them, doth not leave the ninety and nine in the wilderness, and go after that which is lost, until he find it?",
      "Which of you men, if you had one hundred sheep, and lost one of them, wouldn't leave the ninety-nine in the wilderness, and go after the one that was lost, until he found it?",
      "What man among you, if he has a hundred sheep and loses one of them, does not leave the ninety-nine in the open pasture and go after the one that is lost until he finds it?" ],
    [ 14, 30, 9, "For if ye turn again unto the LORD, your brethren and your children shall find compassion before them that lead them captive, so that they shall come again into this land: for the LORD your God is gracious and merciful, and will not turn away his face from you, if ye return unto him.",
      "For if you turn again to Yahweh, your brothers and your children will find compassion.", "For if you return to the LORD, your brothers and sons will receive compassion." ]
  ].freeze

  def seed_bible_text
    rows = VERSES.flat_map do |book, ch, v, kjv, web, bsb|
      { "kjv" => kjv, "web" => web, "bsb" => bsb }.map { |t, text| { translation: t, book: book, chapter: ch, verse: v, text: text } }
    end
    ScriptureVerse.insert_all!(rows)
  end
end
