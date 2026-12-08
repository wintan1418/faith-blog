import { Controller } from "@hotwired/stimulus"

// Admin → Outreach: fills [Name] and [Organisation] into the template subject
// and message as the admin types them. Once the admin edits the subject or
// message by hand, that field is theirs and is left alone.
export default class extends Controller {
  static targets = [ "name", "organisation", "subject", "body" ]
  static values = { subject: String, body: String }

  connect() {
    this.touched = { subject: false, body: false }
    // An invite being edited (or re-shown after an error) already has its own text.
    if (this.hasSubjectTarget && this.subjectTarget.value && this.subjectTarget.value !== this.subjectValue) this.touched.subject = true
    if (this.hasBodyTarget && this.bodyTarget.value && !this.bodyTarget.value.includes("[Name]") && this.bodyTarget.value.trim() !== this.bodyValue.trim()) this.touched.body = true
    this.fill()
  }

  edited(event) {
    if (event.target === this.subjectTarget) this.touched.subject = true
    if (event.target === this.bodyTarget) this.touched.body = true
  }

  fill() {
    const name = (this.hasNameTarget && this.nameTarget.value.trim()) || "[Name]"
    const org = (this.hasOrganisationTarget && this.organisationTarget.value.trim()) || "[Organisation]"
    const put = (text) => text.replaceAll("[Name]", name).replaceAll("[Organisation]", org)
    if (this.hasSubjectTarget && !this.touched.subject) this.subjectTarget.value = put(this.subjectValue)
    if (this.hasBodyTarget && !this.touched.body) this.bodyTarget.value = put(this.bodyValue)
  }
}
