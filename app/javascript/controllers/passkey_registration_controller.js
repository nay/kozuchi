import { Controller } from "@hotwired/stimulus"
import { credentialToJSON, REGISTRATION_LOCK } from "../webauthn"

// 端末にパスキーを作らせ、その結果を添えてフォームを送る
export default class extends Controller {
  static targets = ["form", "credential", "submit", "unsupported", "message"]
  static values = { optionsUrl: String, duplicateMessage: String, failureMessage: String }

  connect() {
    if (!window.PublicKeyCredential?.parseCreationOptionsFromJSON) {
      this.formTarget.classList.add("hidden")
      this.unsupportedTarget.classList.remove("hidden")
      if (!window.isSecureContext) console.warn("パスキーは、https か localhost で開いたページでしか使えません。")
    }
  }

  async register(event) {
    event.preventDefault()
    this.messageTarget.classList.add("hidden")
    this.submitTarget.disabled = true // 端末での操作が済むまで、続けて押されないようにする
    // 作ったパスキーが小槌に保存される前に、ほかのタブが、まだこのパスキーの無い一覧を端末に渡して消させないよう、ロックを持っておく。フォームを送ったときは、画面が移るとブラウザが解放する
    const registering = new Promise(resolve => { this.finishRegistering = resolve })
    navigator.locks.request(REGISTRATION_LOCK, { mode: "shared" }, () => registering)

    try {
      const response = await fetch(this.optionsUrlValue, { headers: { Accept: "application/json" }, redirect: "manual" })
      // 切り替え中や、切り替え元・先のアカウントが消えたときは転送され、ログインしていないときは 401 が返る。どちらも登録できないので、開き直してホームやログインの画面に移す（切り替え中のときは、操作できない理由も出る）
      if (response.type === "opaqueredirect" || response.status === 401) {
        location.reload()
        return
      }
      const options = PublicKeyCredential.parseCreationOptionsFromJSON(await response.json())
      const credential = await navigator.credentials.create({ publicKey: options })
      this.credentialTarget.value = JSON.stringify(credentialToJSON(credential, ["attestationObject"]))
      this.formTarget.submit() // submit() は submit イベントを起こさないので、register は繰り返し呼ばれない
    } catch (error) {
      this.finishRegistering()
      if (error.name === "NotAllowedError") {
        // 利用者が取り消したときにも出るので、画面には何も出さない。タイムアウトなど、取り消し以外で出たときに調べられるよう、コンソールには残す
        console.warn(error)
      } else if (error.name === "InvalidStateError") {
        this.showMessage(this.duplicateMessageValue)
      } else {
        this.showMessage(this.failureMessageValue)
        // ROOT_URL のホストを、開いたページのホストともその親ドメインとも違うものに設定すると、ブラウザが SecurityError で止め、サーバーには何も届かない。立てた人が気づけるよう、コンソールに残す
        console.error(error)
      }
      this.submitTarget.disabled = false
    }
  }

  // 登録の後にブラウザの「戻る」で戻ると、押せないまま残るため
  enable() {
    this.submitTarget.disabled = false
  }

  showMessage(text) {
    this.messageTarget.textContent = text
    this.messageTarget.classList.remove("hidden")
  }
}
