# frozen_string_literal: true

# Brethren Packs (BrethrenPack): make a list of people, share its link, and
# let others follow everyone in it with one tap. A pack's page is public;
# making, editing and following need an account.
class BrethrenPacksController < ApplicationController
  before_action :authenticate_user!, except: %i[index show]
  before_action :set_pack, except: %i[index new create]
  before_action :require_owner!, only: %i[edit update destroy add_member]
  member_rate_limit to: 20, within: 10.minutes, only: %i[create], name: "packs-create"
  member_rate_limit to: 30, within: 10.minutes, only: %i[follow_all], name: "packs-follow-all"
  member_rate_limit to: 120, within: 10.minutes, only: %i[add_member remove_member], name: "packs-members"

  ADD_RESULTS = 12

  def index
    @featured = BrethrenPack.by_active_owner.featured.includes(:user).limit(12)
    return unless user_signed_in?

    @mine = current_user.brethren_packs.order(updated_at: :desc)
    @in = BrethrenPack.by_active_owner.where(id: current_user.brethren_pack_memberships.select(:brethren_pack_id))
                      .where.not(user_id: current_user.id).includes(:user).order(updated_at: :desc).limit(12)
  end

  def show
    @people = @pack.people_for(current_user)
    @following_ids = user_signed_in? ? current_user.active_follows.where(following_id: @people.map(&:id)).pluck(:following_id) : []
    @to_follow = user_signed_in? ? @people.count { |person| person.id != current_user.id && !@following_ids.include?(person.id) } : @people.size
  end

  def new
    @pack = current_user.brethren_packs.new
  end

  def create
    @pack = current_user.brethren_packs.new(pack_params)
    if @pack.save
      redirect_to edit_pack_path(@pack), notice: "Your pack is ready. Now add some people."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
    load_people_to_add
  end

  def update
    if @pack.update(pack_params)
      redirect_to pack_path(@pack), notice: "Pack saved."
    else
      load_people_to_add
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @pack.destroy
    redirect_to packs_path, notice: "Pack deleted."
  end

  def follow_all
    added = @pack.follow_all_for(current_user)
    BrethrenSuggestions.expire(current_user.id)
    notice = added.positive? ? "You're now following #{helpers.pluralize(added, "more person", plural: "more people")} from this pack." : "You already follow everyone in this pack."
    redirect_to pack_path(@pack), notice: notice
  end

  def add_member
    person = User.active.find_by(id: params[:user_id])
    if person && @pack.add_person(person)
      redirect_to edit_pack_path(@pack, q: params[:q].presence), notice: "Added #{person.display_name}."
    else
      redirect_to edit_pack_path(@pack, q: params[:q].presence),
                  alert: @pack.errors.full_messages.first || "That person can't be added to a pack."
    end
  end

  # The owner takes someone out, or a member takes themselves out.
  def remove_member
    person = User.find_by(id: params[:user_id])
    return redirect_to(pack_path(@pack), alert: "Not allowed.") unless person && (@pack.owned_by?(current_user) || person == current_user)

    @pack.remove_person(person)
    if @pack.owned_by?(current_user)
      redirect_to edit_pack_path(@pack), notice: "Removed #{person.display_name}."
    else
      redirect_to pack_path(@pack), notice: "You've left this pack."
    end
  end

  # Admins pick the packs shown on People.
  def feature
    return redirect_to(pack_path(@pack), alert: "Access denied.") unless current_user.admin_or_moderator?

    @pack.update_column(:featured_at, @pack.featured? ? nil : Time.current)
    redirect_to pack_path(@pack), notice: @pack.featured? ? "Featured on People." : "No longer featured."
  end

  private

  def set_pack
    @pack = BrethrenPack.by_active_owner.includes(:user).find_by!(slug: params[:slug])
  end

  def require_owner!
    redirect_to pack_path(@pack), alert: "Only the person who made this pack can change it." unless @pack.owned_by?(current_user)
  end

  def pack_params
    params.expect(brethren_pack: %i[title description])
  end

  # Edit page: search results to add, or (with no search) people the owner follows.
  def load_people_to_add
    @query = params[:q].to_s.strip.first(60)
    @in_pack = @pack.people_for(current_user)
    taken = @in_pack.map(&:id)
    pool = BrethrenPack.listable_users.where.not(id: taken).where.not(id: current_user.blocked_user_ids.presence || [ 0 ])
    pool = @query.present? ? pool.member_search(@query) : pool.where(id: current_user.active_follows.select(:following_id))
    @to_add = pool.includes(profile: { avatar_attachment: :blob }).limit(ADD_RESULTS)
  end
end
