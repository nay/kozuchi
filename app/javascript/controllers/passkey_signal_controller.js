import { Controller } from "@hotwired/stimulus"
import { REGISTRATION_LOCK } from "../webauthn"

// 小槌に登録されていないパスキーが、端末やパスワード管理ソフトに残ってログインの候補に出ないよう、画面を開いたときに WebAuthn の Signal API を呼び、端末から消させる
// 消させるパスキーの ID が分かっているときは credentialId を、登録中のパスキーの一覧に無いものを消させるときは acceptedUrl（一覧を返す URL）を渡す
export default class extends Controller {
  static values = { rpId: String, credentialId: String, acceptedUrl: String }

  async connect() {
    try {
      if (this.hasCredentialIdValue) {
        await window.PublicKeyCredential?.signalUnknownCredential?.({ rpId: this.rpIdValue, credentialId: this.credentialIdValue })
      } else {
        await this.signalAccepted()
      }
    } catch (error) {
      console.warn(error) // 端末から消せなくても、利用者の操作には差し支えないので、画面には出さない
    }
  }

  // 一覧を画面に埋め込むと、画面が作られたあとにほかのタブで登録されたパスキーまで消させてしまうので、埋め込まずに、呼ぶ直前に取ること
  async signalAccepted() {
    if (!window.PublicKeyCredential?.signalAllAcceptedCredentials) return
    if (performance.getEntriesByType("navigation")[0]?.type === "back_forward") return // ログアウトしたあとに「戻る」で開かれると、一覧を取るときに Basic 認証の入力を求められてしまうため
    const { held } = await navigator.locks.query()
    if (held.some(lock => lock.name === REGISTRATION_LOCK)) return // ほかのタブで登録している途中のパスキーは、まだ一覧に入らず、消させてしまうため。次にログインしたときに消させる
    const response = await fetch(this.acceptedUrlValue, { headers: { Accept: "application/json" }, redirect: "manual" })
    if (response.ok) await PublicKeyCredential.signalAllAcceptedCredentials(await response.json()) // ほかのタブで切り替えやログアウトをしていると、一覧を受け取れない
  }
}
