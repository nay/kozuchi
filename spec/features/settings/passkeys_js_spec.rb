require 'spec_helper'

describe Settings::PasskeysController, type: :feature, js: true do
  fixtures :users, :accounts, :preferences

  # パスキーは IP アドレスのホストでは作れないので、localhost で開く。受け付けるオリジンも合わせる
  before do
    origin = "http://localhost:#{Capybara.current_session.server.port}"
    @allowed_origins = WebAuthn.configuration.allowed_origins
    Capybara.app_host = origin
    WebAuthn.configuration.allowed_origins = [origin]
  end
  after do
    Capybara.app_host = nil
    WebAuthn.configuration.allowed_origins = @allowed_origins
  end

  include_context "太郎 logged in"

  # ブラウザに、指紋認証などを済ませたことにする仮想の認証器をつなぐ
  def add_virtual_authenticator
    browser_page = page.driver.browser.page
    browser_page.command("WebAuthn.enable", enableUI: false)
    browser_page.command("WebAuthn.addVirtualAuthenticator", options: {
      protocol: "ctap2", transport: "internal", hasResidentKey: true, hasUserVerification: true, isUserVerified: true
    })
  end

  describe "パスキーの登録" do
    before do
      visit "/settings/passkeys"
      add_virtual_authenticator
      fill_in 'passkey_name', with: 'iPhone'
      click_button '新しいパスキーを登録'
    end

    it "登録され、一覧に出る" do
      expect(flash_notice).to have_content('パスキー「iPhone」を登録しました。')
      expect(page).to have_css('td', text: 'iPhone')
      expect(users(:taro).passkeys.map(&:name)).to eq ['iPhone']
    end

    context "同じ端末のパスキーを、もう一度登録しようとしたとき" do
      before do
        flash_notice # 1つ目の登録が済むのを待つ
        fill_in 'passkey_name', with: 'iPhone2'
        click_button '新しいパスキーを登録'
      end
      it "登録済みだと出て、登録されない" do
        expect(page).to have_content('この端末のパスキーは、すでに登録されています。')
        expect(users(:taro).passkeys.map(&:name)).to eq ['iPhone']
      end
    end
  end

  describe "パスキーの削除" do
    before do
      users(:taro).passkeys.create!(name: 'iPhone', external_id: 'taro-id', public_key: 'public-key')
      visit "/settings/passkeys"
      accept_confirm { click_link '削除' }
    end

    it "削除され、一覧から消える" do
      expect(flash_notice).to have_content('パスキー「iPhone」を削除しました。')
      expect(page).to have_content('パスキーは登録されていません。')
    end
  end
end
