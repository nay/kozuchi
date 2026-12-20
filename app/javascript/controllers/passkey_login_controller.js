import { Controller } from "@hotwired/stimulus"
import { base64url } from "../webauthn"

// サーバーで確かめるのに要る項目だけを JSON にする
function credentialToJSON(credential) {
  return {
    type: credential.type,
    id: credential.id,
    rawId: base64url(credential.rawId),
    response: {
      clientDataJSON: base64url(credential.response.clientDataJSON),
      authenticatorData: base64url(credential.response.authenticatorData),
      signature: base64url(credential.response.signature),
      userHandle: credential.response.userHandle && base64url(credential.response.userHandle),
    },
  }
}

// 端末のパスキーでログインする。「パスキーでログイン」ボタンのほか、ログインID 欄の自動入力の候補からも選べるようにする
// 端末が返した結果をログインのフォームに入れて送るので、「ログイン状態を記憶」のチェックも一緒に届く
export default class extends Controller {
  static targets = ["credential", "button", "message"]
  static values = { optionsUrl: String }

  connect() {
    if (!window.PublicKeyCredential?.parseRequestOptionsFromJSON) {
      if (!window.isSecureContext) console.warn("パスキーは、https か localhost で開いたページでしか使えません。")
      return
    }
    this.buttonTarget.classList.remove("hidden")
    this.startAutofill()
  }

  disconnect() {
    this.autofillAbortController?.abort()
  }

  async login() {
    this.autofillAbortController?.abort() // 自動入力の候補を出している間は、ほかのパスキーの要求を始められないため
    this.buttonTarget.disabled = true // 端末での操作が済むまで、続けて押されないようにする
    if (await this.authenticate({})) return
    this.buttonTarget.disabled = false
    this.startAutofill() // 取り消されたときなどに、自動入力の候補にまた出るようにする
  }

  // ログインの後にブラウザの「戻る」で戻ると、押せないまま、前の結果が入ったまま残るため
  reset() {
    this.buttonTarget.disabled = false
    this.credentialTarget.value = ""
  }

  async startAutofill() {
    if (!await PublicKeyCredential.isConditionalMediationAvailable?.()) return
    this.autofillAbortController = new AbortController()
    this.authenticate({ mediation: "conditional", signal: this.autofillAbortController.signal })
  }

  // 端末にパスキーを選ばせ、選ばれたらフォームを送って true を返す
  async authenticate(requestOptions) {
    this.messageTarget.classList.add("hidden")
    try {
      const response = await fetch(this.optionsUrlValue, { headers: { Accept: "application/json" } })
      const publicKey = PublicKeyCredential.parseRequestOptionsFromJSON(await response.json())
      const credential = await navigator.credentials.get({ publicKey, ...requestOptions })
      this.credentialTarget.value = JSON.stringify(credentialToJSON(credential))
      this.element.submit() // submit() は submit イベントを起こさないので、パスワードの入力を求める処理を通らない
      return true
    } catch (error) {
      if (error.name === "AbortError") {
        // ボタンが押されて、自動入力の要求を止めたとき
      } else if (error.name === "NotAllowedError") {
        // 利用者が取り消したときにも出るので、画面には何も出さない。タイムアウトなど、取り消し以外で出たときに調べられるよう、コンソールには残す
        console.warn(error)
      } else {
        this.messageTarget.textContent = "パスキーでログインできませんでした。お手数ですが、もう一度お試しください。"
        this.messageTarget.classList.remove("hidden")
        console.error(error)
      }
      return false
    }
  }
}
