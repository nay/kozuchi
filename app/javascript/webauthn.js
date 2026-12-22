// ArrayBuffer などを base64url の文字列にする。すでに文字列ならそのまま返す
function base64url(value) {
  if (typeof value === "string") return value
  const bytes = value instanceof ArrayBuffer ? new Uint8Array(value) : new Uint8Array(value.buffer, value.byteOffset, value.byteLength)
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")
}

// 端末が返した credential のうち、サーバーで確かめるのに要る項目（response は clientDataJSON と responseKeys）だけを JSON にする
// パスワード管理ソフトの拡張機能が返す credential は、toJSON が無い、例外を出す、バッファを符号化せずに返す、といったことがあるので、toJSON は使わない
export function credentialToJSON(credential, responseKeys) {
  const response = { clientDataJSON: base64url(credential.response.clientDataJSON) }
  for (const key of responseKeys) response[key] = credential.response[key] && base64url(credential.response[key])
  return { type: credential.type, id: credential.id, rawId: base64url(credential.rawId), response }
}

// パスキーを登録している途中（端末に作らせ始めてから、小槌に保存されて画面が移るまで）のタブが持つロックの名前
export const REGISTRATION_LOCK = "passkey-registration"
