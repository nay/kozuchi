WebAuthn.configure do |config|
  # ここに書いたオリジンで作られたパスキーだけを受け付ける。ROOT_URL がブラウザで開く URL と違うと、パスキーの登録もログインもできないので、合わせて設定すること
  config.allowed_origins = [ROOT_URL]
  config.rp_name = "小槌"
end
