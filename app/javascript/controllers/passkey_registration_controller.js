import { Controller } from "@hotwired/stimulus"

// 端末にパスキーを作らせ、その結果を添えてフォームを送る
export default class extends Controller {
  static targets = ["form", "credential", "submit", "unsupported", "message"]
  static values = { optionsUrl: String }

  connect() {
    if (!window.PublicKeyCredential?.parseCreationOptionsFromJSON) {
      this.formTarget.classList.add("hidden")
      this.unsupportedTarget.classList.remove("hidden")
    }
  }

  async register(event) {
    event.preventDefault()
    this.messageTarget.classList.add("hidden")
    this.submitTarget.disabled = true // 端末での操作が済むまで、続けて押されないようにする

    try {
      const response = await fetch(this.optionsUrlValue, { headers: { Accept: "application/json" } })
      const options = PublicKeyCredential.parseCreationOptionsFromJSON(await response.json())
      const credential = await navigator.credentials.create({ publicKey: options })
      this.credentialTarget.value = JSON.stringify(credential.toJSON())
      this.formTarget.submit() // submit() は submit イベントを起こさないので、register は繰り返し呼ばれない
    } catch (error) {
      // 利用者が取り消したとき（NotAllowedError）は、何も出さない
      if (error.name === "InvalidStateError") {
        this.showMessage("この端末のパスキーは、すでに登録されています。")
      } else if (error.name !== "NotAllowedError") {
        this.showMessage("パスキーを登録できませんでした。お手数ですが、もう一度登録してください。")
      }
      this.submitTarget.disabled = false
    }
  }

  showMessage(text) {
    this.messageTarget.textContent = text
    this.messageTarget.classList.remove("hidden")
  }
}
