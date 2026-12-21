import { Controller } from "@hotwired/stimulus"
import { credentialToJSON } from "../webauthn"

// 端末のパスキーでログインする。「パスキーでログイン」ボタンのほか、ログインID 欄の自動入力の候補からも選べるようにする
// 端末が返した結果をログインのフォームに入れて送るので、「ログイン状態を記憶」のチェックも一緒に届く
export default class extends Controller {
  static targets = ["credential", "button", "message"]
  static values = { optionsUrl: String, failureMessage: String }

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
    this.messageTarget.classList.add("hidden")
    try {
      await this.authenticate({ publicKey: await this.fetchRequestOptions() })
    } catch (error) {
      if (error.name === "NotAllowedError") {
        // 利用者が取り消したときにも出るので、画面には何も出さない。タイムアウトなど、取り消し以外で出たときに調べられるよう、コンソールには残す
        console.warn(error)
      } else {
        this.messageTarget.textContent = this.failureMessageValue
        this.messageTarget.classList.remove("hidden")
        console.error(error)
      }
      this.buttonTarget.disabled = false
      this.startAutofill() // 自動入力の候補にまた出るようにする
    }
  }

  // ログインの後にブラウザの「戻る」で戻ると、押せないまま、前の結果や失敗の文言が残ったままになり、自動入力の要求も止まっているため
  reset(event) {
    if (!this.fetchingAutofillOptions) this.buttonTarget.disabled = false // 自動入力のチャレンジを受け取っている途中なら、受け取り終わったときに押せるようになるので、ここでは戻さない
    this.credentialTarget.value = ""
    this.messageTarget.classList.add("hidden")
    if (event.persisted && this.autofillAbortController) this.startAutofill() // パスキーに対応していないブラウザでは始めない（autofillAbortController が無い）
  }

  async startAutofill() {
    this.autofillAbortController?.abort()
    this.autofillAbortController = new AbortController() // 対応しているかを確かめている間にボタンが押されても、止められるよう、先に作る
    const { signal } = this.autofillAbortController
    if (!await PublicKeyCredential.isConditionalMediationAvailable?.()) return
    if (signal.aborted) return // 確かめている間にボタンが押されたときは、取りに行かない
    try {
      // session にはチャレンジが 1 つしか残らないので、ここで取りに行ったチャレンジが session に入り終わるまで、ボタンからもう一つ取りに行かせない
      this.buttonTarget.disabled = true
      this.fetchingAutofillOptions = true
      let publicKey
      try {
        publicKey = await this.fetchRequestOptions()
      } finally {
        // 受け取っている途中で次の受け取りが始まったとき（bfcache から戻ったときなど）は、ボタンとフラグをあとの受け取りに任せる
        if (this.autofillAbortController.signal === signal) {
          this.fetchingAutofillOptions = false
          this.buttonTarget.disabled = false
        }
      }
      await this.authenticate({ publicKey, mediation: "conditional", signal })
    } catch (error) {
      if (error.name !== "AbortError") console.warn(error) // 利用者が操作しなくても始まるので、失敗しても画面には出さない
    }
  }

  // チャレンジを受け取る。途中で取り消しても、サーバーでは処理が続いてチャレンジが session に入るので、signal を渡さないこと
  async fetchRequestOptions() {
    const response = await fetch(this.optionsUrlValue, { headers: { Accept: "application/json" } })
    return PublicKeyCredential.parseRequestOptionsFromJSON(await response.json())
  }

  // 端末にパスキーを選ばせ、選ばれたらフォームを送る
  async authenticate(requestOptions) {
    const credential = await navigator.credentials.get(requestOptions)
    this.credentialTarget.value = JSON.stringify(credentialToJSON(credential, ["authenticatorData", "signature", "userHandle"]))
    this.element.submit() // ログインのボタンを押さずに送るので、パスワードの入力を求める処理（welcome.js）を通らない
  }
}
