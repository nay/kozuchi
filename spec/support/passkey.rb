# パスキーを使う JS の feature spec で使う
shared_context "パスキーを使えるブラウザ" do
  # パスキーは IP アドレスのホストでは作れないので、localhost で開く。受け付けるオリジンも合わせる
  before do
    origin = "http://localhost:#{Capybara.current_session.server.port}"
    @allowed_origins = WebAuthn.configuration.allowed_origins
    @rp_id = WebAuthn.configuration.rp_id
    Capybara.app_host = origin
    WebAuthn.configuration.allowed_origins = [origin]
    WebAuthn.configuration.rp_id = 'localhost'
  end
  after do
    Capybara.app_host = nil
    WebAuthn.configuration.allowed_origins = @allowed_origins
    WebAuthn.configuration.rp_id = @rp_id
  end

  # ブラウザに、指紋認証などを済ませたことにする仮想の認証器をつなぎ、その ID を返す
  def add_virtual_authenticator
    browser_page = page.driver.browser.page
    browser_page.command("WebAuthn.enable", enableUI: false)
    browser_page.command("WebAuthn.addVirtualAuthenticator", options: {
      protocol: "ctap2", transport: "internal", hasResidentKey: true, hasUserVerification: true, isUserVerified: true
    })['authenticatorId']
  end

  # 仮想の認証器（端末）に保存されているパスキーの数
  def credentials_count_on_authenticator
    page.driver.browser.page.command("WebAuthn.getCredentials", authenticatorId: @authenticator_id)['credentials'].size
  end

  # 画面が端末に消させてからパスキーが消えるまでには間があるので、消えるのを待つ
  def expect_no_credentials_on_authenticator
    page.document.synchronize(Capybara.default_max_wait_time, errors: [Capybara::ExpectationNotMet]) do
      raise Capybara::ExpectationNotMet, "端末にパスキーが残っています" unless credentials_count_on_authenticator == 0 # RSpec の expect の失敗は、synchronize が受け取らず、待たずに終わってしまう
    end
  end
end
