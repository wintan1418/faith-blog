# frozen_string_literal: true

# Tech Bro's pathways: from beginner to job-ready in a field, in four stages
# (Foundations, Core skills, Build and prove it, Job-ready), each with free
# resources that were checked before adding (config/pathways/*.yml).
module Pathways
  Pathway = Data.define(:slug, :title, :icon, :tagline, :why, :roles, :months, :stages)
  Stage = Data.define(:number, :title, :weeks, :goal, :resources, :project, :tips)
  Resource = Data.define(:name, :url, :note)

  ORDER = %w[software-engineering cyber-security data-ai cloud-devops ui-ux-design human-resources].freeze

  module_function

  def all
    @all ||= ORDER.map { |slug| load(slug) }.freeze
  end

  def slugs = ORDER

  def find(slug) = all.find { |p| p.slug == slug.to_s }

  def load(slug)
    y = YAML.load_file(Rails.root.join("config/pathways/#{slug}.yml"))
    stages = y["stages"].each_with_index.map do |s, i|
      Stage.new(number: i + 1, title: s["title"], weeks: s["weeks"], goal: s["goal"],
                resources: s["resources"].map { |name, url, note| Resource.new(name: name, url: url, note: note) },
                project: s["project"], tips: Array(s["tips"]))
    end
    Pathway.new(slug: y["slug"], title: y["title"], icon: y["icon"], tagline: y["tagline"], why: y["why"],
                roles: y["roles"], months: y["months"], stages: stages)
  end

  def done_stages(user, slug)
    return [] unless user
    PathwayProgress.where(user: user, pathway: slug.to_s).order(:stage).pluck(:stage)
  end

  def job_ready?(user) = user && PathwayProgress.where(user: user).group(:pathway).having("COUNT(*) >= 4").exists?
end
