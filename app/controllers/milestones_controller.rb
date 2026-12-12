# frozen_string_literal: true

# "Celebrate": share a milestone to the feed as a card others can congratulate
# in one tap. The form can arrive filled in from something just added to the
# professional profile (an experience, a certification, a school) or a pathway.
class MilestonesController < ApplicationController
  before_action :authenticate_user!

  def new
    @kind = Milestone.kind(params[:kind]) || Milestone::KINDS.values.first
    @prefill = prefill
  end

  def create
    note = params[:note].to_s.gsub(/\r\n?/, "\n").strip.first(Milestone::NOTE_MAX)
    data = Milestone.build(kind: params[:kind], title: params[:title], org: params[:org], years: params[:years],
                           thanks: params[:thanks] == "1")
    unless data
      return redirect_to new_milestone_path(kind: params[:kind]), alert: "Tell us a little more so we can share it."
    end

    info = Milestone.new(Milestone.kind(data["kind"]), data)
    body = note.present? ? note.split(/\n{2,}/).map { |para| "<div>#{ERB::Util.html_escape(para).gsub("\n", "<br>")}</div>" }.join : "<div>#{ERB::Util.html_escape(info.announcement)}</div>"
    # Published straight away; the usual AI check runs afterwards, as for any breath.
    post = current_user.posts.build(content: body, milestone: data, status: :published, moderation_status: :approved)
    if post.save
      redirect_to post_path(post), status: :see_other, notice: "Shared. Your brethren can now celebrate with you."
    else
      redirect_to new_milestone_path(kind: data["kind"]), alert: post.errors.full_messages.to_sentence.presence || "Couldn't share that."
    end
  end

  private

  # Fill the form from the member's own profile entry, when the link names one.
  def prefill
    if (experience = current_user.experiences.find_by(id: params[:experience]))
      { title: experience.title, org: experience.organization }
    elsif (certification = current_user.certifications.find_by(id: params[:certification]))
      { title: certification.name, org: certification.issuer }
    elsif (education = current_user.educations.find_by(id: params[:education]))
      { title: [ education.qualification, education.field_of_study ].compact_blank.join(", "), org: education.school }
    else
      { title: params[:title].to_s.first(Milestone::TITLE_MAX), org: params[:org].to_s.first(Milestone::ORG_MAX),
        years: params[:years].to_i.clamp(0, 80).nonzero? }
    end
  end
end
