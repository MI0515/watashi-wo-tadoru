import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "status", "thread"]

  connect() {
    this.waitingForReply = false
    this.reset()
  }

  start() {
    this.element.setAttribute("aria-busy", "true")

    // 送信する値を維持したまま、待機中の書き換えを防ぐ
    this.inputTargets.forEach((input) => {
      input.readOnly = true
    })

    this.statusTarget.textContent = "ミツメイトが返答を考えています。"
    this.statusTarget.hidden = false

    if (this.hasThreadTarget) {
      this.waitingForReply = true

      if (this.hasInputTarget) {
        this.showPendingMessage()
      }

      this.threadTarget.scrollTop = this.threadTarget.scrollHeight
    }
  }

  showPendingMessage() {
    this.pendingMessage?.remove()

    const message = document.createElement("div")
    message.className = "message user"

    const body = document.createElement("div")
    body.className = "message-body"

    const speaker = document.createElement("span")
    speaker.className = "sr-only"
    speaker.textContent = "あなた"

    const bubble = document.createElement("p")
    bubble.className = "bubble"

    // 入力をHTMLとして解釈させず、そのまま文章として表示する
    bubble.textContent = this.inputTarget.value

    body.append(speaker, bubble)
    message.append(body)
    this.threadTarget.append(message)
    this.pendingMessage = message
  }

  beforeRender(event) {
    if (!this.waitingForReply || !this.hasThreadTarget) return

    const nextThread = event.detail.newBody.querySelector(
      `#${this.threadTarget.id}`
    )
    if (!nextThread) return

    const thread = this.threadTarget
    const scrollTop = thread.scrollTop
    const nearBottom =
      thread.scrollHeight - scrollTop - thread.clientHeight <= 80

    this.waitingForReply = false

    // 画面全体が置き換わるため、更新後の会話欄へ位置を引き継ぐ
    const render = event.detail.render
    event.detail.render = async (...args) => {
      await render(...args)

      requestAnimationFrame(() => {
        if (!nextThread.isConnected) return

        nextThread.scrollTop = nearBottom
          ? nextThread.scrollHeight
          : scrollTop
      })
    }
  }

  finish(event) {
    this.reset()

    // サーバーの応答を確認できない場合は、入力を消さずに状況を伝える
    if (!event.detail.success && !event.detail.fetchResponse) {
      this.waitingForReply = false
      this.statusTarget.textContent =
        "通信状況を確認できませんでした。入力内容はこの画面に残しています。"
      this.statusTarget.hidden = false
    }
  }

  reset() {
    this.element.removeAttribute("aria-busy")

    this.inputTargets.forEach((input) => {
      input.readOnly = false
    })

    this.pendingMessage?.remove()
    this.pendingMessage = null
    this.statusTarget.hidden = true
  }
}
