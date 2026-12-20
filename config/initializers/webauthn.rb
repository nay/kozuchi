WebAuthn.configure do |config|
  # ここに書いたオリジンで作られたパスキーだけを受け付ける（ROOT_URL の設定のしかたは hosting.rb を参照）
  config.allowed_origins = [ROOT_URL]
  config.rp_name = "小槌"
end
