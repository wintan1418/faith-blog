# frozen_string_literal: true

require "test_helper"

# A release's slides can each carry a recorded demo: the Nth attached demo
# goes on the Nth slide marked [[demo]], or [[demo:N]] picks one.
class AnnouncementDemosTest < ActiveSupport::TestCase
  def release(body)
    Announcement.create!(kind: :release, title: "New", body: body)
  end

  def attach_demo(announcement, name, poster: true)
    announcement.demos.attach(io: file_fixture("demo.mp4").open, filename: "#{name}.mp4", content_type: "video/mp4")
    return unless poster

    announcement.demo_posters.attach(io: file_fixture("status-photo.jpg").open, filename: "#{name}.jpg", content_type: "image/jpeg")
  end

  test "markers give a slide an action, a demo, or both" do
    slides = release(<<~BODY).slides
      📖 Fellowship - Read a passage together [[fellowship]] [[demo]]
      🌅 21 Days - One small thing a day [[demo]] [[together]]
      👀 Hover card - Rest on a name [[computers]] [[demo]]
      🌧️ Rain - Quiet rain [[background_rain]]
    BODY

    assert_equal [ "fellowship", "together", nil, "background_rain" ], slides.map(&:action)
    assert_equal [ 1, 2, 3, nil ], slides.map(&:demo)
    assert_equal [ false, false, true, false ], slides.map(&:computers_only?)
    assert_equal "Read a passage together", slides.first.text
    assert_equal "Rest on a name", slides.third.text
  end

  test "[[demo:N]] picks a demo by number" do
    slides = release("One - a [[demo:2]]\nTwo - b [[demo:1]]").slides

    assert_equal [ 2, 1 ], slides.map(&:demo)
  end

  test "demos pair with slides and posters in the order they were attached" do
    announcement = release("No demo - plain\nFirst - a [[demo]]\nSecond - b [[demo]]\nThird - c [[demo]]")
    attach_demo(announcement, "first")
    attach_demo(announcement, "second")
    slides = announcement.reload.slides

    assert_nil announcement.demo_for(slides[0])
    assert_equal "first.mp4", announcement.demo_for(slides[1]).file.filename.to_s
    assert_equal "first.jpg", announcement.demo_for(slides[1]).poster.filename.to_s
    assert_equal "second.mp4", announcement.demo_for(slides[2]).file.filename.to_s
    assert announcement.demo_for(slides[2]).video?
    assert_nil announcement.demo_for(slides[3]), "a slide asking for a third demo has none yet"
  end

  test "a demo without a poster, and a picture demo" do
    announcement = release("Clip - a [[demo]]\nPicture - b [[demo]]")
    attach_demo(announcement, "clip", poster: false)
    announcement.demos.attach(io: file_fixture("celebration_art.png").open, filename: "still.png", content_type: "image/png")
    clip, picture = announcement.reload.slides.map { |slide| announcement.demo_for(slide) }

    assert_nil clip.poster
    assert_not picture.video?
  end

  test "a wide recording is landscape, a phone one is not" do
    announcement = release("Clip - a [[demo]]")
    attach_demo(announcement, "clip")
    demo = announcement.reload.demo_for(announcement.slides.first)
    demo.file.update!(metadata: demo.file.metadata.merge("width" => 390, "height" => 844))
    demo.poster.update!(metadata: demo.poster.metadata.merge("width" => 780, "height" => 1688))
    assert_not demo.landscape?

    demo.file.update!(metadata: demo.file.metadata.merge("width" => 1280, "height" => 800))
    assert demo.landscape?
  end

  test "only clips and pictures can be demos" do
    announcement = Announcement.new(kind: :release, title: "New", body: "A - b [[demo]]")
    announcement.demos.attach(io: StringIO.new("hello"), filename: "notes.txt", content_type: "text/plain")

    assert_not announcement.valid?
    assert_includes announcement.errors[:demos].join, "mp4"
  end
end
