import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dialog", "image", "caption"]

  open(event) {
    this.trigger = event.currentTarget
    const source = this.trigger.querySelector("img")
    this.imageTarget.src = source.currentSrc || source.src
    this.imageTarget.alt = source.alt
    this.captionTarget.textContent = this.trigger.dataset.caption
    this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }

  dismiss(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  restoreFocus() {
    if (this.trigger?.isConnected) this.trigger.focus()
  }

  disconnect() {
    if (this.hasDialogTarget && this.dialogTarget.open) this.dialogTarget.close()
  }
}
