WebAuthn.configure do |config|
  # ROOT_URL のオリジン（スキーム・ホスト・ポート）で作られたパスキーだけを受け付ける（ROOT_URL の設定のしかたは hosting.rb を参照）
  root_url = URI(ROOT_URL.downcase) # ブラウザは小文字にしたオリジンを送るので、大文字を含むホストでも一致するようにする
  raise "ROOT_URL には http(s):// から始まる URL を設定すること（例: https://kozuchi.example.com）: #{ROOT_URL}" unless root_url.is_a?(URI::HTTP) && root_url.host.present?
  config.allowed_origins = [root_url.origin]
  config.rp_id = root_url.host # 開いたページのホストが、これともそのサブドメインとも違うと、端末でパスキーを作る前にブラウザが止める。サブドメイン（www 付きなど）で開いたときは、端末にパスキーができてから、サーバーが allowed_origins で断る
  config.rp_name = "小槌"
end
