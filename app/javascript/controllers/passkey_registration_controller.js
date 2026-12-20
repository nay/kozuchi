import { Controller } from "@hotwired/stimulus"

// ArrayBuffer などを base64url の文字列にする。すでに文字列ならそのまま返す
function base64url(value) {
  if (typeof value === "string") return value
  const bytes = value instanceof ArrayBuffer ? new Uint8Array(value) : new Uint8Array(value.buffer, value.byteOffset, value.byteLength)
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")
}

// サーバーで確かめるのに要る項目だけを JSON にする
// パスワード管理ソフトの拡張機能が返す credential は、toJSON が無い、例外を出す、バッファを符号化せずに返す、といったことがあるので、toJSON は使わない
function credentialToJSON(credential) {
  return {
    type: credential.type,
    id: credential.id,
    rawId: base64url(credential.rawId),
    response: {
      clientDataJSON: base64url(credential.response.clientDataJSON),
      attestationObject: base64url(credential.response.attestationObject),
    },
  }
}

// 端末にパスキーを作らせ、その結果を添えてフォームを送る
export default class extends Controller {
  static targets = ["form", "credential", "submit", "unsupported", "message"]
  static values = { optionsUrl: String }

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

    try {
      const response = await fetch(this.optionsUrlValue, { headers: { Accept: "application/json" }, redirect: "manual" })
      // 切り替え中や、切り替え元・先のアカウントが消えたときは転送され、ログインしていないときは 401 が返る。どちらも登録できないので、開き直してホームやログインの画面に移す（切り替え中のときは、操作できない理由も出る）
      if (response.type === "opaqueredirect" || response.status === 401) {
        location.reload()
        return
      }
      const options = PublicKeyCredential.parseCreationOptionsFromJSON(await response.json())
      const credential = await navigator.credentials.create({ publicKey: options })
      this.credentialTarget.value = JSON.stringify(credentialToJSON(credential))
      this.formTarget.submit() // submit() は submit イベントを起こさないので、register は繰り返し呼ばれない
    } catch (error) {
      if (error.name === "NotAllowedError") {
        // 利用者が取り消したときにも出るので、画面には何も出さない。タイムアウトなど、取り消し以外で出たときに調べられるよう、コンソールには残す
        console.warn(error)
      } else if (error.name === "InvalidStateError") {
        this.showMessage("この端末のパスキーは、すでに登録されています。")
      } else {
        this.showMessage("パスキーを登録できませんでした。お手数ですが、もう一度登録してください。")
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
