import { Controller } from "@hotwired/stimulus"

// Copies the source element's value to the clipboard and announces the
// result in a polite live region.
export default class extends Controller {
  static targets = ["source", "status"]

  async copy() {
    try {
      await navigator.clipboard.writeText(this.sourceTarget.value)
      this.statusTarget.textContent = "Copied to clipboard."
    } catch {
      this.sourceTarget.select()
      this.statusTarget.textContent = "Couldn't copy automatically. The token is selected; copy it manually."
    }
  }
}
