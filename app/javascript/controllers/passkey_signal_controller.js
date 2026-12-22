import { Controller } from "@hotwired/stimulus"
import { REGISTRATION_LOCK } from "../webauthn"

// 小槌に登録されていないパスキーが、端末やパスワード管理ソフトに残ってログインの候補に出ないよう、画面を開いたときに、登録の状況を端末に知らせる（WebAuthn の Signal API）
// method には PublicKeyCredential の signalUnknownCredential か signalAllAcceptedCredentials を、options にはその引数を渡す
export default class extends Controller {
  static values = { method: String, options: Object }

  async connect() {
    if (!window.PublicKeyCredential?.[this.methodValue]) return // 対応していないブラウザでは何もしない
    try {
      const { held } = await navigator.locks.query()
      if (held.some(lock => lock.name === REGISTRATION_LOCK)) return // ほかのタブで登録している途中のパスキーを消させないため。次に画面を開いたときに知らせる
      await PublicKeyCredential[this.methodValue](this.optionsValue)
    } catch (error) {
      console.warn(error) // 知らせられなくても、利用者の操作には差し支えないので、画面には出さない
    }
  }
}
