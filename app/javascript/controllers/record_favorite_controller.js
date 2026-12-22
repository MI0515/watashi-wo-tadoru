import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["button", "error"]

  rememberFocus() {
    this.restoreFocus = document.activeElement === this.buttonTarget

    this.element.querySelectorAll(".favorite-feedback").forEach((message) => {
      message.hidden = true
    })
  }

  beforeStreamRender(event) {
    const stream = event.detail.newStream
    const target = stream.getAttribute("target")
    const card = this.element.closest(".record-card")
    const removingCard =
      stream.getAttribute("action") === "remove" &&
      card !== null &&
      target === card.id

    if (target !== this.element.id && !removingCard) return

    const id = this.element.id
    const shouldRestore = this.restoreFocus
    const previousButton = this.buttonTarget
    const neighboringButtons = [
      card?.nextElementSibling?.querySelector(".favorite-button"),
      card?.previousElementSibling?.querySelector(".favorite-button")
    ]
    const render = event.detail.render

    event.detail.render = async (...args) => {
      await render(...args)

      requestAnimationFrame(() => {
        if (!shouldRestore) return

        const activeElement = document.activeElement

        // 待機中に別の操作へ移った場合は、フォーカスを奪わない
        if (
          activeElement !== document.body &&
          activeElement !== document.documentElement &&
          activeElement !== previousButton
        ) return

        if (removingCard) {
          const nextButton = neighboringButtons.find(
            (button) => button?.isConnected && !button.disabled
          )
          const destination = nextButton ||
            document.querySelector(".record-tab[aria-current='page']")

          destination?.focus({ preventScroll: true })
        } else {
          document.getElementById(id)
            ?.querySelector(".favorite-button")
            ?.focus({ preventScroll: true })
        }
      })
    }
  }

  finish(event) {
    const { success, fetchResponse } = event.detail
    const isStream = fetchResponse?.response.headers
      .get("Content-Type")?.includes("text/vnd.turbo-stream.html")

    if (success || isStream) return

    // 応答を受け取れなくても、サーバー側では更新済みの可能性がある
    this.errorTarget.textContent =
      "更新結果を確認できませんでした。通信状況を確認し、ページを再読み込みして登録状態を確認してください。"
    this.errorTarget.hidden = false

    if (this.restoreFocus && document.activeElement === document.body) {
      this.buttonTarget.focus({ preventScroll: true })
    }
  }
}
