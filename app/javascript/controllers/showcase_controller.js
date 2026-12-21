import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["slide", "status", "controls"]

  connect() {
    this.index = 0
    this.controlsTargets.forEach((controls) => { controls.hidden = false })
    this.render()
  }

  previous() {
    this.index = (this.index - 1 + this.slideTargets.length) % this.slideTargets.length
    this.render()
  }

  next() {
    this.index = (this.index + 1) % this.slideTargets.length
    this.render()
  }

  render() {
    this.slideTargets.forEach((slide, index) => {
      const active = index === this.index
      slide.hidden = !active
      slide.inert = !active
    })
    const activeSlide = this.slideTargets[this.index]
    this.statusTarget.textContent = activeSlide.dataset.label
    this.dispatch("activate", { target: activeSlide, bubbles: false })
  }
}
