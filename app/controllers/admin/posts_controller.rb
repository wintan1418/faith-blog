# frozen_string_literal: true

class Admin::PostsController < ApplicationController
  before_action :authenticate_admin!
  layout "admin"
  before_action :set_post, only: [ :show, :edit, :update, :destroy, :feature, :unfeature ]

  def index
    @pagy, @posts = pagy(Post.includes(:user, :room).order(created_at: :desc), items: 20)
    @pinned = Post.where(featured: true).includes(:user).order(updated_at: :desc).to_a
  end

  # Clear every pin on the feed in one go (each one is logged, as a single unpin is).
  def unpin_all
    pinned = Post.where(featured: true).to_a
    Post.where(id: pinned.map(&:id)).update_all(featured: false, updated_at: Time.current)
    pinned.each { |post| ModerationLog.log_action(moderator: current_user, action: "unfeatured_post", target: post, notes: "Unpin all") }
    redirect_to admin_posts_path, notice: pinned.any? ? "Unpinned #{helpers.pluralize(pinned.size, 'breath')}." : "Nothing was pinned."
  end

  def show
  end

  def edit
  end

  def update
    if @post.update(post_params)
      redirect_to admin_post_path(@post), notice: "Post updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @post.destroy
    ModerationLog.log_action(moderator: current_user, action: "deleted_post", target: @post)
    redirect_to admin_posts_path, notice: "Post deleted."
  end

  def feature
    @post.update(featured: true)
    ModerationLog.log_action(moderator: current_user, action: "featured_post", target: @post)
    redirect_to admin_post_path(@post), notice: "Post featured."
  end

  def unfeature
    @post.update(featured: false)
    ModerationLog.log_action(moderator: current_user, action: "unfeatured_post", target: @post)
    redirect_back fallback_location: admin_post_path(@post), notice: "Post unpinned."
  end

  private

  def set_post
    @post = Post.find(params[:id])
  end

  def post_params
    params.expect(post: [ :title, :status, :featured, :room_id ])
  end
end
