import { Controller } from "@hotwired/stimulus"

// Copies the source element's value to the clipboard and announces the
// result in a polite live region. The (translated) messages come from the
// copied and failed values.
export default class extends Controller {
  static targets = ["source", "status"]
  static values = { copied: String, failed: String }

  async copy() {
    try {
      await navigator.clipboard.writeText(this.sourceTarget.value)
      this.statusTarget.textContent = this.copiedValue
    } catch {
      this.sourceTarget.select()
      this.statusTarget.textContent = this.failedValue
    }
  }
}
