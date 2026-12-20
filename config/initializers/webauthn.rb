WebAuthn.configure do |config|
  # ROOT_URL のオリジン（スキーム・ホスト・ポート）で作られたパスキーだけを受け付ける（ROOT_URL の設定のしかたは hosting.rb を参照）
  root_url = URI(ROOT_URL)
  config.allowed_origins = [root_url.origin]
  config.rp_id = root_url.host # ホストが違うときは、端末でパスキーを作る前にブラウザが止める
  config.rp_name = "小槌"
end
