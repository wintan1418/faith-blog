import { Controller } from "@hotwired/stimulus"

// Share to my Status: show the community picker only for "A community".
export default class extends Controller {
  static targets = [ "audience", "community" ]

  audienceChanged() {
    if (this.hasCommunityTarget) this.communityTarget.hidden = this.audienceTarget.value !== "community"
  }
}
