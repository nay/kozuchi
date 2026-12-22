import { Controller } from "@hotwired/stimulus"

// 小槌に登録されていないパスキーが、端末やパスワード管理ソフトに残ってログインの候補に出ないよう、画面を開いたときに、登録の状況を端末に知らせる（WebAuthn の Signal API）
// method には PublicKeyCredential の signalUnknownCredential か signalAllAcceptedCredentials を、options にはその引数を渡す
export default class extends Controller {
  static values = { method: String, options: Object }

  async connect() {
    try {
      await window.PublicKeyCredential?.[this.methodValue]?.(this.optionsValue) // 対応していないブラウザでは何もしない
    } catch (error) {
      console.warn(error) // 知らせられなくても、利用者の操作には差し支えないので、画面には出さない
    }
  }
}
