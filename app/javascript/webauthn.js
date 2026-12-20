// ArrayBuffer などを base64url の文字列にする。すでに文字列ならそのまま返す
// パスワード管理ソフトの拡張機能が返す credential は、toJSON が無い、例外を出す、バッファを符号化せずに返す、といったことがあるので、サーバーに送る JSON は toJSON を使わず、これで組み立てること
export function base64url(value) {
  if (typeof value === "string") return value
  const bytes = value instanceof ArrayBuffer ? new Uint8Array(value) : new Uint8Array(value.buffer, value.byteOffset, value.byteLength)
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")
}
