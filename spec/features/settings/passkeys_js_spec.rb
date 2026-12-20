require 'spec_helper'

describe Settings::PasskeysController, type: :feature, js: true do
  fixtures :users, :accounts, :preferences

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

  include_context "太郎 logged in"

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

  describe "パスキーの登録" do
    before do
      visit settings_passkeys_path
      @authenticator_id = add_virtual_authenticator
    end

    context "シングルログインで切り替えていないとき" do
      before do
        fill_in 'passkey_name', with: name
        click_button '新しいパスキーを登録'
      end

      context "名前があるとき" do
        let(:name) { 'iPhone' }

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
          it "登録済みだと出て登録されず、登録のボタンはまた押せる" do
            expect(page).to have_content('この端末のパスキーは、すでに登録されています。')
            expect(page).to have_button('新しいパスキーを登録', disabled: false)
            expect(users(:taro).passkeys.map(&:name)).to eq ['iPhone']
          end
        end
      end

      context "名前が空白だけのとき" do
        let(:name) { '　' }
        it "送られず、端末にもパスキーが作られない" do
          expect(page).to have_css('input#passkey_name:invalid')
          # 名前を直して登録できたときに、端末のパスキーがその1つだけなら、空白だけの名前では作られていない
          fill_in 'passkey_name', with: 'iPhone'
          click_button '新しいパスキーを登録'
          expect(flash_notice).to have_content('パスキー「iPhone」を登録しました。')
          expect(credentials_count_on_authenticator).to eq 1
          expect(users(:taro).passkeys.map(&:name)).to eq ['iPhone']
        end
      end
    end

    context "画面を開いたあとで、ほかのタブからシングルログインでhanakoさんに切り替えたとき" do
      fixtures :friend_requests, :friend_permissions
      before do
        users(:taro).single_logins.create!(login: 'hanako', password: 'hanako')
        within_window(open_new_window) do
          visit home_path
          click_button 'taroさんでログイン中'
          click_link 'hanakoさんのアカウントへ移動'
          expect(flash_notice).to have_content('hanakoさんの家計簿に移動しました。') # 切り替えが済むのを待つ
        end
        fill_in 'passkey_name', with: 'iPhone'
        click_button '新しいパスキーを登録'
      end
      it "開き直されてホームに戻り、切り替え中は操作できないことが出て、パスキーは作られない" do
        expect(page).to have_current_path(home_path)
        expect(page).to have_css('.alert-danger', text: 'hanakoさんに切り替えているあいだは操作できません。taroさんのアカウントに戻ってから操作してください。')
        expect(credentials_count_on_authenticator).to eq 0
        expect(users(:taro).passkeys).to be_empty
      end
    end
  end

  describe "パスキーの削除" do
    before do
      users(:taro).passkeys.create!(name: 'iPhone', external_id: 'taro-id', public_key: 'public-key')
      visit settings_passkeys_path
      accept_confirm { click_link '削除' }
    end

    it "削除され、一覧から消える" do
      expect(flash_notice).to have_content('パスキー「iPhone」を削除しました。')
      expect(page).to have_content('パスキーは登録されていません。')
    end
  end
end
