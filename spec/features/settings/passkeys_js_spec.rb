require 'spec_helper'

describe Settings::PasskeysController, type: :feature, js: true do
  fixtures :users, :accounts, :preferences

  include_context "パスキーを使えるブラウザ"
  include_context "太郎 logged in"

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
      visit settings_passkeys_path
      @authenticator_id = add_virtual_authenticator
      fill_in 'passkey_name', with: 'iPhone'
      click_button '新しいパスキーを登録'
      expect(flash_notice).to have_content('パスキー「iPhone」を登録しました。') # 登録が済むのを待つ
      expect(credentials_count_on_authenticator).to eq 1
      accept_confirm { click_link '削除' }
    end

    it "削除され、一覧からも端末からも消える" do
      expect(flash_notice).to have_content('パスキー「iPhone」を削除しました。')
      expect(page).to have_content('パスキーは登録されていません。')
      expect_no_credentials_on_authenticator
    end
  end

  describe "端末への知らせ" do
    context "削除したパスキーが端末に残っていて、ほかのタブで登録の途中のとき" do
      before do
        visit settings_passkeys_path
        @authenticator_id = add_virtual_authenticator
        fill_in 'passkey_name', with: 'iPhone'
        click_button '新しいパスキーを登録'
        flash_notice # 登録が済むのを待つ
        users(:taro).passkeys.destroy_all
        within_window(open_new_window) do
          visit settings_passkeys_path
          page.execute_script("navigator.credentials.create = () => new Promise(() => {})") # 端末での操作が済まないままにする
          fill_in 'passkey_name', with: 'iPad'
          click_button '新しいパスキーを登録'
          expect(page).to have_button('新しいパスキーを登録', disabled: true)
        end
      end

      it "登録の途中のパスキーを消させないよう、管理画面を開いても知らされず、端末のパスキーは残る" do
        visit settings_passkeys_path
        sleep 0.5 # 知らされれば消えるだけの間を置く
        expect(credentials_count_on_authenticator).to eq 1
      end
    end
  end
end
