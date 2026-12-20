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
      this.credentialTarget.value = JSON.stringify(credentialToJSON(credential))
      this.formTarget.submit() // submit() は submit イベントを起こさないので、register は繰り返し呼ばれない
    } catch (error) {
      // 利用者が取り消したとき（NotAllowedError）は、何も出さない
      if (error.name === "InvalidStateError") {
        this.showMessage("この端末のパスキーは、すでに登録されています。")
      } else if (error.name !== "NotAllowedError") {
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
