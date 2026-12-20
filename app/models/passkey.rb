class Passkey < ApplicationRecord
  belongs_to :user

  validates :name, presence: true

  # ログインで端末が返した値（credential）を確かめ、使われたパスキーを返す。小槌が知らないパスキー（削除したものなど）なら nil を返す
  # 確かめられないときは例外を出す。形の崩れた値には、WebAuthn::Error のほかにも、さまざまな例外が出る
  def self.authenticate(credential_json, challenge)
    credential = WebAuthn::Credential.from_get(credential_json)
    passkey = find_by(external_id: credential.id) # 利用者はパスキーから決める。WebAuthn の仕様にある userHandle の照合はしない（userHandle は署名の対象ではなく、照合しても防げるものが無いため）。userHandle で利用者を引くように変えるときは、照合を足すこと
    return nil unless passkey

    credential.verify(challenge, public_key: passkey.public_key, sign_count: passkey.sign_count, user_verification: true)
    passkey.update!(sign_count: credential.sign_count, last_used_at: Time.current)
    passkey
  end
end
