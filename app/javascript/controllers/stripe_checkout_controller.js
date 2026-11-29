import { Controller } from "@hotwired/stimulus"

// Mounts Stripe Embedded Checkout for a Checkout Session created on the
// server. Stripe.js (js.stripe.com, allowed by the checkout page's CSP) is
// loaded on demand; when payment finishes Stripe sends the browser to the
// session's return URL.
export default class extends Controller {
  static targets = ["mount", "status"]
  // loadError is the (translated) message shown when Checkout can't load.
  static values = { scriptUrl: String, publishableKey: String, clientSecret: String, loadError: String }

  async connect() {
    try {
      const Stripe = await this.loadStripe()
      if (!this.element.isConnected) return

      const stripe = Stripe(this.publishableKeyValue)
      const clientSecret = this.clientSecretValue
      const init = stripe.createEmbeddedCheckoutPage || stripe.initEmbeddedCheckout
      this.checkout = await init.call(stripe, { fetchClientSecret: async () => clientSecret })
      if (!this.element.isConnected) return this.disconnect()

      this.checkout.mount(this.mountTarget)
      this.statusTarget.textContent = ""
      this.statusTarget.hidden = true
    } catch (error) {
      this.statusTarget.textContent = this.loadErrorValue
    }
  }

  disconnect() {
    this.checkout?.destroy()
    this.checkout = null
  }

  loadStripe() {
    if (window.Stripe) return Promise.resolve(window.Stripe)

    return new Promise((resolve, reject) => {
      const script = document.createElement("script")
      script.src = this.scriptUrlValue
      script.async = true
      script.addEventListener("load", () => window.Stripe ? resolve(window.Stripe) : reject(new Error("Stripe.js missing")))
      script.addEventListener("error", () => reject(new Error("Stripe.js failed to load")))
      document.head.appendChild(script)
    })
  }
}
