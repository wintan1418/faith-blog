# frozen_string_literal: true

# The first posts waiting on a newly claimed page: its owner and admins
# publish or discard them from the page ("Your first post is ready").
class PageDraftsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_draft

  def publish
    if @draft.update(status: :published)
      redirect_to org_page_path(@page), notice: "Published as #{@page.name}."
    else
      redirect_to org_page_path(@page), alert: @draft.errors.full_messages.to_sentence
    end
  end

  def destroy
    @draft.destroy
    redirect_to org_page_path(@page), notice: "Draft discarded."
  end

  private

  def set_draft
    @page = Page.find_by_handle!(params[:handle])
    raise ActiveRecord::RecordNotFound unless @page.manager?(current_user)

    @draft = @page.waiting_drafts.find_by!(slug: params[:id])
  end
end
